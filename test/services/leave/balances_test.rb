require "test_helper"
require Rails.root.join("db/migrate/20261231090001_fix_leave_balances")

class LeaveBalancesTest < ActiveSupport::TestCase
  include ActiveSupport::Testing::TimeHelpers
  include ActiveJob::TestHelper

  setup do
    travel_to Time.zone.local(2026, 12, 15, 12)
    @profile = employee_profiles(:emp_a1)
    @hr      = users(:hr_a)
    @type    = companies(:studio_a).leave_types.create!(name: "Annual", category: :annual, default_days: 21)
  end

  def balance(year = 2026, **attrs)
    LeaveBalance.build_default(profile: @profile, leave_type: @type, year: year).tap { |b| b.update!(attrs) }
  end

  def used(year) = LeaveBalance.find_by(employee_profile: @profile, leave_type: @type, year: year)&.used_days

  def set_remaining(balance, days)
    result = Leave::OverrideBalanceService.call(balance: balance, new_remaining: days, admin: @hr)
    assert result.success?, result.error
    balance.reload
  end

  def ask(from, to)
    Leave::RequestService.call(profile: @profile, leave_type: @type, params: { start_date: from, end_date: to })
  end

  def review(request, approved: true)
    Leave::ReviewService.call(request: request, reviewer: @hr, approved: approved)
  end

  test "HR's number is saved as typed the first time, whatever it was before" do
    b = balance(used_days: 5)
    [21, 10, "7.5", 0, 21].each { |days| assert_equal days.to_d, set_remaining(b, days).remaining_days }
  end

  test "21 days saves as 21 with monthly earning, and never grows past it" do
    @type.update!(accrues_monthly: true)
    travel_to Time.zone.local(2026, 2, 10)
    b = balance
    assert_equal 3.5, b.remaining_days
    set_remaining(b, 21)
    assert_equal 21, b.remaining_days
    travel_to Time.zone.local(2026, 12, 10)
    assert_equal 21, b.remaining_days
  end

  test "monthly earning keeps growing after the first request" do
    @type.update!(accrues_monthly: true)
    travel_to Time.zone.local(2026, 2, 10)
    assert ask("2026-02-12", "2026-02-13").success?
    travel_to Time.zone.local(2026, 6, 10)
    assert_equal 10.5, LeaveBalance.find_by!(employee_profile: @profile, year: 2026).remaining_days
  end

  test "leave for next year comes off next year" do
    result = ask("2027-01-04", "2027-01-08")
    assert result.success?, result.error
    assert review(result.value).success?
    assert_nil used(2026)
    assert_equal 5, used(2027)
  end

  test "leave over New Year is split between the years" do
    balance(used_days: 17)
    result = ask("2026-12-28", "2027-01-05")
    assert result.success?, result.error
    assert review(result.value).success?
    assert_equal 21, used(2026)
    assert_equal 5, used(2027)
  end

  test "too many days are refused for the year they fall in, and leave no balance behind" do
    balance(used_days: 18)
    assert_match(/3.0 days remaining/, ask("2026-12-28", "2027-01-05").error)
    assert_match(/for 2027/, ask("2027-02-01", "2027-02-28").error)
    assert_nil used(2027)
  end

  test "a request can be declined when the balance is too low" do
    b = balance
    request = ask("2026-12-20", "2026-12-24").value
    set_remaining(b, 0)
    request = LeaveRequest.find(request.id)
    assert_not review(request).success?
    assert review(request.reload, approved: false).success?
  end

  # ── The data repair ────────────────────────────────────────────

  def repair = ActiveRecord::Migration.suppress_messages { FixLeaveBalances.new.up }

  def old_request(from, to, status, balance, **attrs)
    LeaveRequest.new(employee_profile: @profile, leave_type: @type, leave_balance: balance,
                     start_date: from, end_date: to, status: status, requested_at: Time.current,
                     total_days: (Date.parse(to) - Date.parse(from)).to_i + 1, **attrs).tap { |r| r.save!(validate: false) }
  end

  test "repair restores the number HR typed" do
    # Old code: 1.8 left, HR typed 21, so it stored 21 + 19.2 and showed 40.2.
    b = balance(accrued_days: 21, override_days: 19.2, overridden_at: 1.day.ago)
    repair
    assert_equal 21, b.reload.remaining_days
  end

  test "repair moves 2027 leave to 2027 and gives the days back to 2026" do
    b = balance(used_days: 19)
    january  = old_request("2027-01-04", "2027-01-08", "approved", b)
    new_year = old_request("2026-12-28", "2027-01-02", "approved", b)
    waiting  = old_request("2027-03-01", "2027-03-03", "pending", b)
    repair
    assert_equal 12, used(2026)
    assert_equal 7, used(2027)
    assert_equal [2027, 2026, 2027], [january, new_year, waiting].map { |r| r.reload.leave_balance.year }
    assert review(waiting).success?
    assert_equal 10, used(2027)
  end

  test "repair keeps HR's number when it was typed after the 2027 leave was approved" do
    b = balance(used_days: 5, accrued_days: 15, override_days: 0, overridden_at: Time.current)
    old_request("2027-01-04", "2027-01-08", "approved", b, reviewed_at: 2.days.ago)
    repair
    assert_equal 10, b.reload.remaining_days
    assert_equal 5, used(2027)
  end
end
