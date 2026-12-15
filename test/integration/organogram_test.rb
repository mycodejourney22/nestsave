require "test_helper"

# The organogram is the first page where every employee sees the whole company,
# so what it shows matters as much as who can open it.
class OrganogramTest < ActionDispatch::IntegrationTest
  include OrgChartTestHelper

  setup do
    Rack::Attack.reset!
    @slug = companies(:studio_a).slug
  end

  def chart_path = "/#{@slug}/organisation"
  def lines_path = "/#{@slug}/admin/reporting_lines"

  def patch_line(membership, target)
    patch "#{lines_path}/#{membership.id}", params: { reporting_line: { reports_to_id: target&.id.to_s } }
  end

  # ── Privacy ────────────────────────────────────────────────────

  test "no private field about a colleague appears, and the only email is the manager's" do
    employee_profiles(:emp_a2).update!(phone: "07700900123", personal_email: "lucy.home@example.org",
                                       address_line_1: "9 Secret Street", city: "Hiddenville", postcode: "ZZ1 9ZZ",
                                       date_of_birth: Date.new(1991, 2, 3), nationality: "Testlandian")
    SalaryHistory.create!(employee_profile: employee_profiles(:emp_a2), amount: 4321.98, currency: "GBP", reason: "Starting salary",
                          effective_date: Date.new(2024, 1, 1), changed_by: users(:hr_a).id)
    sign_in users(:emp_a1)

    [chart_path, "/#{@slug}/employee/dashboard", "/#{@slug}/employee/profile"].each do |path|
      get path
      assert_response :success
      ["07700900123", "lucy.home", "Secret Street", "Hiddenville", "ZZ1 9ZZ", "1991", "Testlandian", "4321", "4,321",
       "EMP-T005", users(:emp_a2).email].each do |secret|
        assert_not_includes response.body, secret, "#{path} shows #{secret}"
      end
      emails = response.body.scan(/[\w.+-]+@[\w-]+\.[\w.]+/).uniq - [users(:emp_a1).email]
      assert_empty emails - [users(:manager_a).email], path
    end

    get chart_path
    assert_match "Lucy Park", response.body
    assert_select "#my_line a[href='mailto:#{users(:manager_a).email}']", text: "Email Tunde"
  end

  test "people who aren't active don't appear anywhere on the page" do
    %w[pending suspended left].each { |s| add_person("Hidden #{s.capitalize}", status: s, team: teams(:production)) }
    sign_in users(:emp_a1)
    get chart_path
    assert_no_match "Hidden", response.body
    assert_select "#people_count", text: "6 people"
    assert_select "#org_boxes h3", text: /Production · 2 people/
    assert_select "#org_list summary", text: /Tunde Manager.*2 people/m
  end

  test "company A never shows company B's people" do
    sign_in users(:emp_a1)
    get chart_path
    assert_no_match(/Bella HR|Ben Employee|B Team/, response.body)
    get "/studio-b/organisation"
    assert_redirected_to root_path
  end

  test "a person in two companies sees each organogram separately" do
    sign_in users(:admin_a)
    get chart_path
    assert_no_match "Bella HR", response.body
    get "/studio-b/organisation"
    assert_match "Bella HR", response.body
    assert_no_match "Lucy Park", response.body
  end

  # ── Access ─────────────────────────────────────────────────────

  test "every role can open the organogram" do
    %i[admin_a hr_a manager_a emp_a1 emp_other_team].each do |key|
      sign_in users(key)
      get chart_path
      assert_response :success, key.to_s
      assert_select "#org_boxes [aria-current], #org_boxes", minimum: 1
      assert_select "a[href='#{chart_path}']", text: /Organogram/
      sign_out :user
    end
  end

  test "signed-out visitors can't open it" do
    get chart_path
    assert_redirected_to new_user_session_path
  end

  test "employees and managers are denied on every reporting lines route" do
    %i[manager_a emp_a1].each do |key|
      sign_in users(key)
      get lines_path
      assert_redirected_to root_path
      patch_line cm(:emp_other_team), cm(:hr_a)
      assert_redirected_to root_path
      patch "#{lines_path}/set_owner", params: { owner_membership_id: cm(:admin_a).id }
      assert_redirected_to root_path
      get chart_path
      assert_select "a[href='#{lines_path}']", 0
      sign_out :user
    end
    assert_nil cm(:emp_other_team).reload.reports_to_id
    assert_nil companies(:studio_a).reload.owner_membership_id
  end

  # ── The organogram ─────────────────────────────────────────────

  test "marks you, opens your team on the phone list and links to nobody" do
    sign_in users(:emp_a1)
    get chart_path
    assert_select "#org_boxes [aria-current=true]", text: /James Miller\s*You/
    assert_select "#org_list details[open]", 1
    assert_select "#org_list details[open] summary", text: /Tunde Manager/
    assert_select "#org_boxes a, #org_list a", 0
  end

  test "the owner sees their direct reports instead of a reporting line" do
    sign_in users(:admin_a)
    get chart_path
    assert_select "#my_line h2", text: "Your direct reports"
    assert_select "#my_line li", 3
    assert_select "#my_line a", 0
  end

  test "with no active super admin the page says to ask HR" do
    cm(:admin_a).update_columns(status: "left")
    sign_in users(:emp_other_team)
    get chart_path
    assert_response :success
    assert_select "#my_line", text: /Ask HR/
    get "/#{@slug}/employee/dashboard"
    assert_select "#your_manager", text: /Ask HR/
  end

  test "the page's query count doesn't grow with the number of people" do
    sign_in users(:emp_a1)
    get chart_path
    before = count_queries { get chart_path }
    6.times { |i| add_person("Extra #{i}", team: teams(:production)) }
    assert_equal before, count_queries { get chart_path }
  end

  # ── Dashboard and profile ──────────────────────────────────────

  test "dashboard and profile show who you report to" do
    sign_in users(:emp_a1)
    get "/#{@slug}/employee/dashboard"
    assert_select "#your_manager", text: /Tunde Manager/
    assert_select "#your_manager a[href='mailto:#{users(:manager_a).email}']"
    assert_select "#your_manager a[href='#{chart_path}']"
    get "/#{@slug}/employee/profile"
    assert_select "#overview", text: /Team\s+Production\s+Reports to\s+Tunde Manager/
  end

  test "HR's pending actions say how many teams have no manager" do
    sign_in users(:hr_a)
    get "/#{@slug}/admin/dashboard"
    assert_select "#pending_actions", text: /1 team has no manager/
    cm(:emp_other_team).update!(role: "team_manager", team: teams(:design))
    get "/#{@slug}/admin/dashboard"
    assert_select "#pending_actions", text: /has no manager/, count: 0
  end

  # ── View as ────────────────────────────────────────────────────

  test "view as: the organogram works with the real position, the HR page doesn't" do
    sign_in users(:admin_a)
    %w[employee team_manager].each do |role|
      post "/#{@slug}/view_as", params: { role: role }
      get chart_path
      assert_response :success
      assert_select "#my_line h2", text: "Your direct reports"
      assert_select "#org_boxes h3", text: /Production · 2 people/
      get lines_path
      assert_redirected_to root_path
    end
    post "/#{@slug}/view_as", params: { role: "hr_admin" }
    get lines_path
    assert_response :success
    patch "#{lines_path}/set_owner", params: { owner_membership_id: cm(:admin_a).id }
    assert_redirected_to root_path
    assert_nil companies(:studio_a).reload.owner_membership_id
  end

  # ── HR: reporting lines ────────────────────────────────────────

  test "HR sees every line, where it comes from, and what to check" do
    employee_profiles(:emp_other_team).update!(job_title: "")
    sign_in users(:hr_a)
    get lines_path
    assert_response :success
    assert_select "#check_these", text: /Design has no team manager/
    assert_select "#check_these a[href='/#{@slug}/admin/teams/#{teams(:design).id}/edit']"
    assert_select "#reporting_lines tbody tr", 6
    assert_select "#line_#{cm(:emp_a1).id} select", 0
    assert_select "#line_#{cm(:emp_a1).id} a[href='/#{@slug}/admin/teams/#{teams(:production).id}']", text: "From team: Production"
    assert_select "#line_#{cm(:admin_a).id} select", 0
    assert_select "#line_#{cm(:manager_a).id} select option:first-child", text: "Owner (default)"
    assert_select "#no_job_title a[href='/#{@slug}/admin/employee_profiles/#{employee_profiles(:emp_other_team).id}/edit']"
    assert_select "#owner", 0
    assert_select "nav a[href='#{lines_path}']", text: /Reporting lines\s+1/
    assert_no_match(/Bella HR|Ben Employee/, response.body)
  end

  test "HR sets and clears a line" do
    sign_in users(:hr_a)
    patch_line cm(:emp_other_team), cm(:manager_a)
    assert_redirected_to lines_path
    get lines_path
    assert_select "#line_#{cm(:emp_other_team).id}", text: /Set by HR/
    assert_select "#line_#{cm(:emp_other_team).id} option[selected]", text: "Tunde Manager"
    patch_line cm(:emp_other_team), nil
    assert_nil cm(:emp_other_team).reload.reports_to_id
  end

  test "a refused change shows the reason in that person's row" do
    sign_in users(:hr_a)
    patch_line cm(:manager_a), cm(:emp_a1)
    assert_response :unprocessable_entity
    assert_select "#line_#{cm(:manager_a).id} [role=alert]", text: /already reports to them/
  end

  test "HR can't use people from another company" do
    sign_in users(:hr_a)
    patch_line cm(:emp_other_team), cm(:hr_b)
    assert_response :unprocessable_entity
    patch_line cm(:emp_b), cm(:hr_b)
    assert_redirected_to root_path
    assert_nil cm(:emp_other_team).reload.reports_to_id
    assert_nil cm(:emp_b).reload.reports_to_id
  end

  test "an ignored line is flagged, and saving the row clears it" do
    cm(:emp_other_team).update!(reports_to: cm(:manager_a))
    cm(:manager_a).update!(status: "left")
    sign_in users(:hr_a)
    get lines_path
    assert_select "#check_these", text: /Michael Obi's reporting line is being ignored.*no longer active/m
    patch_line cm(:emp_other_team), nil
    get lines_path
    assert_select "#check_these", text: /ignored/, count: 0
  end

  test "only a super admin can choose between super admins" do
    second = add_person("Second Admin", role: "super_admin")
    created(:admin_a, 3.years.ago)
    sign_in users(:hr_a)
    get lines_path
    assert_select "#owner", text: /Owner: Sam Super/
    assert_select "#owner form", 0
    patch "#{lines_path}/set_owner", params: { owner_membership_id: second.id }
    assert_redirected_to root_path
    assert_nil companies(:studio_a).reload.owner_membership_id
    sign_out :user

    sign_in users(:admin_a)
    patch "#{lines_path}/set_owner", params: { owner_membership_id: second.id }
    assert_redirected_to lines_path
    assert_equal second.id, companies(:studio_a).reload.owner_membership_id
    patch "#{lines_path}/set_owner", params: { owner_membership_id: cm(:hr_a).id }
    assert_equal second.id, companies(:studio_a).reload.owner_membership_id
  end
end
