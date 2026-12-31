require "test_helper"

class TeamLeaveTest < ActionDispatch::IntegrationTest
  include ActiveSupport::Testing::TimeHelpers

  setup do
    Rack::Attack.reset!
    travel_to Time.zone.local(2027, 6, 15, 12)
    @slug = companies(:studio_a).slug
    @type = companies(:studio_a).leave_types.create!(name: "Annual", category: :annual, default_days: 20)
    sick  = companies(:studio_a).leave_types.create!(name: "Sick", category: :sick, requires_balance: false)
    leave :emp_a1, "2027-03-01", "2027-03-10", "approved"          # 10 taken
    leave :emp_a1, "2027-06-14", "2027-06-17", "approved"          # 2 taken, 2 booked
    leave :emp_a1, "2027-10-01", "2027-10-03", "manager_approved"  # 3 awaiting approval
    leave :emp_a2, "2027-05-01", "2027-05-09", "declined"
    leave :emp_a2, "2027-05-01", "2027-05-05", "approved", sick
  end

  def leave(who, from, to, status, type = @type)
    LeaveRequest.create!(employee_profile: employee_profiles(who), leave_type: type,
                         start_date: from, end_date: to, status: status)
  end

  def usage = Leave::TeamUsage.new(company: companies(:studio_a), year: 2027).for_team(teams(:production))

  test "counts days by date and shows people with nothing planned first" do
    person = usage.people.find { |p| p.profile == employee_profiles(:emp_a1) }
    assert_equal [20, 12, 2, 3, 6, 60], [person.allowance, person.taken, person.booked, person.pending, person.left, person.percent]
    assert_equal [60, 12, 20], [usage.allowance, usage.taken, usage.percent]
    assert_equal person, usage.people.last
    assert usage.people.first.nothing_planned?
  end

  test "a studio manager sees only their own studio" do
    sign_in users(:manager_a)
    get "/#{@slug}/manager/team_leave"
    assert_response :success
    assert_select "h2", text: "Production"
    assert_select "tbody tr", 3
    assert_select "h2", text: "Design", count: 0
    get "/#{@slug}/admin/team_leave"
    assert_response :redirect
  end

  test "a manager without a studio sees nobody" do
    company_memberships(:manager_a).update!(team_id: nil)
    sign_in users(:manager_a)
    get "/#{@slug}/manager/team_leave"
    assert_response :success
    assert_select "tbody tr", 0
  end

  test "HR sees every studio in their company, for the year picked" do
    sign_in users(:hr_a)
    get "/#{@slug}/admin/team_leave"
    assert_select "details", 3 # Production, Design, No studio
    assert_select "h2", text: "B Team", count: 0
    get "/#{@slug}/admin/team_leave", params: { year: 2026 }
    assert_select "[aria-current=page]", text: "2026"
    get "/#{@slug}/manager/team_leave"
    assert_redirected_to "/#{@slug}/admin/team_leave"
  end

  test "employees can't open either page" do
    sign_in users(:emp_a1)
    %w[manager admin].each do |area|
      get "/#{@slug}/#{area}/team_leave"
      assert_response :redirect
    end
  end

  test "the pages that show a balance still open" do
    LeaveBalance.build_default(profile: employee_profiles(:emp_a1), leave_type: @type, year: 2028).update!(used_days: 5)
    sign_in users(:emp_a1)
    get "/#{@slug}/employee/leave_requests"
    assert_match "2028: 5 of 20 days already approved", response.body
    get "/#{@slug}/employee/dashboard"
    assert_response :success
    sign_in users(:hr_a)
    get "/#{@slug}/admin/employee_profiles/#{employee_profiles(:emp_a1).id}", params: { tab: "leave" }
    assert_match "2028: 5 of 20 days approved", response.body
    post "/#{@slug}/admin/leave_balances", params: { leave_type_id: @type.id, employee_profile_id: employee_profiles(:emp_a2).id, remaining_days: "21" }
    assert_equal 21, LeaveBalance.find_by!(employee_profile: employee_profiles(:emp_a2), year: 2027).remaining_days
  end
end
