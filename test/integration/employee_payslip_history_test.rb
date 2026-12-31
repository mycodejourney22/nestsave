require "test_helper"

class EmployeePayslipHistoryTest < ActionDispatch::IntegrationTest
  setup do
    Rack::Attack.reset!
    @slug    = companies(:studio_a).slug
    @profile = employee_profiles(:emp_a1)
    payslip 10, 2026, "payslips_sent", { "October fine" => 50 }
    payslip 11, 2026, "finalised",     { "November fine" => 75 }
    payslip 12, 2026, "draft",         { "December fine" => 99 }
    payslip 1,  2027, "payslips_sent", { "January fine" => 25 }
  end

  def payslip(month, year, status, deductions, profile: @profile)
    run = PayrollRun.find_or_create_by!(company: companies(:studio_a), month: month, year: year) do |r|
      r.status  = status
      r.creator = users(:hr_a)
    end
    entry = run.payroll_entries.create!(employee_profile: profile, base_salary: 2000)
    entry.payroll_items.create!(category: "earning", item_type: "base_salary", label: "Base salary", amount: 2000)
    deductions.each do |label, amount|
      entry.payroll_items.create!(category: "deduction", item_type: "fine", label: label, amount: amount, notes: "Late return")
    end
    entry.recalculate!
  end

  def open_tab(profile = @profile)
    get "/#{@slug}/admin/employee_profiles/#{profile.id}", params: { tab: "payslips" }
  end

  test "HR sees finalised and sent payslips, newest first, with the breakdown" do
    sign_in users(:hr_a)
    open_tab
    assert_response :success
    assert_equal ["January 2027", "November 2026", "October 2026"],
                 css_select("details summary p.font-semibold").map { |p| p.text.strip }
    assert_select "details:first-of-type" do
      assert_select "dt", text: /Base salary/
      assert_select "dt", text: /January fine\s+Late return/
      assert_select "summary p.font-bold", text: /1,975\.00/
    end
    assert_select "summary", text: /payslip not sent yet/, count: 1
    assert_no_match "December fine", response.body
  end

  test "another employee's payslips are not mixed in" do
    payslip 10, 2026, "payslips_sent", { "Someone else's fine" => 10 }, profile: employee_profiles(:emp_a2)
    sign_in users(:hr_a)
    open_tab
    assert_select "details", 3
    assert_select "dt", text: /Someone else/, count: 0
  end

  test "shows an empty state" do
    sign_in users(:hr_a)
    open_tab employee_profiles(:emp_a2)
    assert_response :success
    assert_select "p", text: "No payslips yet."
  end

  test "managers and employees can't open it" do
    [:manager_a, :emp_a1].each do |user|
      sign_in users(user)
      open_tab
      assert_response :redirect
      sign_out users(user)
    end
  end
end
