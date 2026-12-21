require "test_helper"

class CheckIns::ServicesTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper
  include OrgChartTestHelper
  include CheckInTestHelper

  setup do
    @company = companies(:studio_a)
    @manager = users(:manager_a)
    @james   = users(:emp_a1)
    @admin   = users(:admin_a)
    travel_to Date.new(2027, 1, 10)
  end

  def pairs(month = JAN)
    CheckIn.where(company: @company, month: month).to_h { |c| [c.report_membership_id, c.manager_membership_id] }
  end

  # ── Opening a month ────────────────────────────────────────────

  test "opens one check-in per person with their resolver manager, and none twice" do
    assert_equal 5, open_month!
    expected = { emp_a1: :manager_a, emp_a2: :manager_a, manager_a: :admin_a, hr_a: :admin_a, emp_other_team: :admin_a }
    assert_equal expected.to_h { |r, m| [cm(r).id, cm(m).id] }, pairs
    assert_equal 0, open_month!
    assert_equal 5, CheckIn.where(company: @company).count
  end

  test "skips pending, suspended, left and people who joined from the 15th" do
    cm(:emp_a1).update!(status: "suspended")
    cm(:emp_a2).update!(status: "left")
    cm(:hr_a).update_columns(status: "pending")
    on_14th = add_person("Early Joiner", team: teams(:production))
    on_15th = add_person("Late Joiner", team: teams(:production))
    on_14th.employee_profile.update!(employment_start_date: Date.new(2027, 1, 14))
    on_15th.employee_profile.update!(employment_start_date: Date.new(2027, 1, 15))
    open_month!
    assert_equal [cm(:manager_a).id, cm(:emp_other_team).id, on_14th.id].sort, pairs.keys.sort
    open_month!(Date.new(2027, 2, 1))
    assert_includes pairs(Date.new(2027, 2, 1)).keys, on_15th.id
  end

  test "nothing opens when turned off or before the company's first month" do
    @company.update!(check_ins_start_on: Date.new(2027, 2, 1))
    assert_equal 0, open_month!
    @company.update!(check_ins_enabled: false)
    assert_equal 0, open_month!(Date.new(2027, 2, 1))
  end

  test "a new company starts the month after signup" do
    company = Company.create!(name: "Fresh Co", payroll_email: "p@fresh.test")
    assert_equal Date.new(2027, 2, 1), company.check_ins_start_on
  end

  test "someone in two companies gets a separate check-in in each" do
    b = companies(:studio_b)
    CompanyMembership.create!(user: @james, company: b, role: "employee", status: "active", created_at: 1.year.ago)
    open_month!
    open_month!(company: b)
    assert_equal 2, CheckIn.joins(:report_membership).where(company_memberships: { user_id: @james.id }).count
  end

  # ── Logging ────────────────────────────────────────────────────

  test "the manager logs it and the report is asked to confirm, without the notes" do
    open_month!
    check_in = check_in_for(:emp_a1)
    title    = "Tunde Manager logged your January check-in. Please confirm it."
    log!(check_in, @manager)
    assert check_in.logged?
    assert_equal @manager.id, check_in.logged_by
    assert_equal [title], check_in_titles(@james)
    assert_enqueued_email_with CheckInMailer, :notice,
      args: [@james, @company, title, "Read the notes, then confirm them or say what isn't right.", "/studio-a/check_ins/#{check_in.id}"]
    assert_no_match SHARED_TEXT, Notification.last.body
  end

  test "only the pair's manager can log, even for a super admin" do
    open_month!
    [@admin, @james, users(:hr_a), users(:emp_a2)].each do |user|
      assert CheckIns::LogService.call(check_in: check_in_for(:emp_a1), user: user, params: log_params).failure?, user.full_name
    end
    assert check_in_for(:emp_a1).due?
  end

  test "agreed actions, format and a sensible date are required" do
    open_month!
    { { agreed_actions: " " } => "Agreed actions are required", { format: "fax" } => "Format is required",
      { held_on: "" } => "Enter the date", { held_on: "2027-01-11" } => "future", { held_on: "2026-12-31" } => "must be in January"
    }.each do |attrs, message|
      check_in = check_in_for(:emp_a1)
      result = CheckIns::LogService.call(check_in: check_in, user: @manager, params: log_params(**attrs))
      assert result.failure?
      assert_match message, result.error
      assert check_in.due?, "the form still treats it as not logged"
    end
    assert check_in_for(:emp_a1).due?
  end

  test "a missed one can be logged for 7 days and is labelled late" do
    open_month!
    travel_to Date.new(2027, 2, 1)
    CheckIns::MonthEndService.call(company: @company)
    travel_to Date.new(2027, 2, 7)
    check_in = log!(check_in_for(:emp_a1), @manager)
    assert check_in.logged_late?
    travel_to Date.new(2027, 2, 8)
    assert CheckIns::LogService.call(check_in: check_in_for(:emp_a2), user: @manager, params: log_params(held_on: "2027-01-20")).failure?
  end

  # ── Editing, confirming, disputing ─────────────────────────────

  test "changing shared notes clears the confirmation; the private note doesn't" do
    open_month!
    check_in = confirm!(log!(check_in_for(:emp_a1), @manager, agreed_actions: "One\nTwo"), @james)
    edit = ->(**attrs) { CheckIns::EditService.call(check_in: check_in, user: @manager, params: log_params(agreed_actions: "One\r\nTwo", **attrs)) }

    assert edit.(private_note: "New secret").success?
    assert check_in.reload.confirmed?
    assert_equal "New secret", check_in.private_note
    assert_equal 1, check_in_titles(@james).size

    assert edit.(blockers: "Different").success?
    assert check_in.reload.logged?
    assert_nil check_in.confirmed_at
    assert_equal "Tunde Manager changed your January check-in. Please confirm it.", check_in_titles(@james).last
  end

  test "a confirmed check-in can be edited for 7 days" do
    open_month!
    check_in = confirm!(log!(check_in_for(:emp_a1), @manager), @james)
    travel_to Date.new(2027, 1, 18)
    assert CheckIns::EditService.call(check_in: check_in, user: @manager, params: { blockers: "x" }).failure?
  end

  test "only the report confirms" do
    open_month!
    check_in = log!(check_in_for(:emp_a1), @manager)
    [@manager, @admin, users(:hr_a), users(:emp_a2)].each do |user|
      assert CheckIns::ConfirmService.call(check_in: check_in, user: user).failure?
    end
    assert confirm!(check_in, @james).confirmed?
  end

  test "a dispute needs a note, tells the manager and owner, and only a confirmation settles it" do
    open_month!
    check_in = log!(check_in_for(:emp_a1), @manager)
    assert CheckIns::DisputeService.call(check_in: check_in, user: @james, note: " ").failure?
    assert CheckIns::DisputeService.call(check_in: check_in, user: @james, note: "We never met").success?
    assert check_in.reload.logged? && check_in.disputed?
    assert_not check_in.done?
    title = "James Miller says the January check-in isn't right."
    assert_equal [title], check_in_titles(@manager)
    assert_equal [title], check_in_titles(@admin)
    assert_empty check_in_titles(users(:hr_a))

    CheckIns::EditService.call(check_in: check_in, user: @manager, params: { blockers: "Fixed" })
    assert check_in.reload.disputed?, "an edit alone doesn't clear it"
    assert_equal 2, check_in_titles(@james).size
    assert confirm!(check_in, @james).done?
    assert_nil check_in.dispute_note
  end

  # ── Cancelling, leaving, asking ────────────────────────────────

  test "HR and super admins cancel with a reason, HR not their own" do
    open_month!
    hr = users(:hr_a)
    cancel = ->(key, user, reason = "Long leave") { CheckIns::CancelService.call(check_in: check_in_for(key), user: user, reason: reason) }
    assert cancel.(:emp_a1, hr, "").failure?
    assert cancel.(:emp_a1, @manager).failure?
    assert cancel.(:hr_a, hr).failure?
    assert cancel.(:emp_a1, hr).success?
    assert cancel.(:hr_a, @admin).success?
    assert check_in_for(:emp_a1).cancelled?
  end

  test "leaving cancels the open check-in and keeps past ones" do
    open_month!
    log!(check_in_for(:emp_a1), @manager)
    open_month!(Date.new(2027, 2, 1))
    cm(:emp_a1).update!(status: "left")
    assert check_in_for(:emp_a1, Date.new(2027, 2, 1)).cancelled?
    assert check_in_for(:emp_a1).logged?
  end

  test "asking for a check-in tells the manager, once a week" do
    ask = -> { CheckIns::RequestService.call(membership: cm(:emp_a1), user: @james) }
    assert ask.call.success?
    assert_equal ["James Miller asked for a check-in."], check_in_titles(@manager)
    assert ask.call.failure?
    assert CheckIns::RequestService.call(membership: cm(:emp_a2), user: users(:emp_a2)).success?, "someone else can still ask"
    travel_to Date.new(2027, 1, 18)
    assert ask.call.success?
    assert CheckIns::RequestService.call(membership: cm(:admin_a), user: @admin).failure?, "the owner reports to nobody"
  end

  # ── Manager changes ────────────────────────────────────────────

  test "a due check-in moves to the new manager, a logged one doesn't" do
    open_month!
    log!(check_in_for(:emp_a2), @manager)
    cm(:manager_a).update!(status: "left")
    assert_equal 1, CheckIns::ReassignService.call(company: @company).value
    assert_equal cm(:admin_a).id, check_in_for(:emp_a1).manager_membership_id
    assert_equal cm(:manager_a).id, check_in_for(:emp_a2).manager_membership_id
    assert_equal ["You now hold the January check-in with James Miller."], check_in_titles(@admin)
    assert_equal 0, CheckIns::ReassignService.call(company: @company).value
  end

  # ── Month end and stats ────────────────────────────────────────

  test "month end marks due ones missed, but cancels suspended people's" do
    open_month!
    cm(:emp_a2).update!(status: "suspended")
    log!(check_in_for(:emp_a1), @manager)
    travel_to Date.new(2027, 2, 1)
    assert_equal 3, CheckIns::MonthEndService.call(company: @company).value
    assert check_in_for(:emp_a1).logged?
    assert check_in_for(:emp_a2).cancelled?
    assert check_in_for(:hr_a).missed_at
  end

  test "stats leave out cancelled ones and don't count disputed as done" do
    open_month!
    confirm!(log!(check_in_for(:emp_a1), @manager), @james)
    log!(check_in_for(:emp_a2), @manager)
    CheckIns::DisputeService.call(check_in: check_in_for(:emp_a2), user: users(:emp_a2), note: "No")
    log!(check_in_for(:hr_a), @admin)
    CheckIns::CancelService.call(check_in: check_in_for(:manager_a), user: @admin, reason: "Leave")
    stats = CheckIns::Stats.new(@company, months: [JAN])
    assert_equal({ total: 2, done: 1, confirmed: 1, missed: 0, disputed: 1 }, stats.cell(cm(:manager_a).id, JAN).to_h)
    assert_equal({ total: 4, done: 2, confirmed: 1, missed: 0, disputed: 1 }, stats.month(JAN).to_h)
    assert_equal :open, stats.cell(cm(:manager_a).id, JAN).state
  end

  # ── Key results ────────────────────────────────────────────────

  test "key results are offered only to a super admin manager, and only the report's own" do
    open_month!
    check_in = check_in_for(:manager_a)
    mine, other = key_results(:a_manager_turnaround), key_results(:a_editors_hired)
    assert_equal [mine], CheckIns::KeyResults.options_for(check_in)
    log!(check_in, @admin, key_result_ids: ["", mine.id, other.id, key_results(:b_kr).id])
    assert_equal [mine.id], check_in.key_result_ids

    set_line(cm(:manager_a), cm(:hr_a))
    CheckIn.where(id: check_in.id).update_all(manager_membership_id: cm(:hr_a).id)
    assert_empty CheckIns::KeyResults.options_for(CheckIn.find(check_in.id)), "OKRs stay private from other managers"
  end
end
