require "test_helper"

# Two fixes the organogram depends on: the owner keeps their role when their
# profile is edited, and a team "managed" by HR says what that means.
class RoleAndTeamManagerFixesTest < ActionDispatch::IntegrationTest
  setup do
    Rack::Attack.reset!
    @slug = companies(:studio_a).slug
    sign_in users(:hr_a)
  end

  # ── Editing the owner's profile ────────────────────────────────

  test "the role dropdown is hidden for a super admin and shown for everyone else" do
    get "/#{@slug}/admin/employee_profiles/#{employee_profiles(:admin_a).id}/edit"
    assert_response :success
    assert_select "select[name='company_membership[role]']", 0

    get "/#{@slug}/admin/employee_profiles/#{employee_profiles(:emp_a1).id}/edit"
    assert_select "select[name='company_membership[role]']", 1
  end

  test "updating a super admin's profile never changes their role" do
    patch "/#{@slug}/admin/employee_profiles/#{employee_profiles(:admin_a).id}",
          params: { company_membership: { role: "employee" }, employee_profile: { job_title: "Founder" } }
    assert_response :redirect
    assert_equal "super_admin", company_memberships(:admin_a).reload.role
    assert_equal "Founder", employee_profiles(:admin_a).reload.job_title
  end

  test "other people's roles can still be changed" do
    patch "/#{@slug}/admin/employee_profiles/#{employee_profiles(:emp_a1).id}",
          params: { company_membership: { role: "hr_admin" }, employee_profile: { job_title: "HR" } }
    assert_equal "hr_admin", company_memberships(:emp_a1).reload.role
  end

  # ── HR or a super admin chosen as a team's manager ─────────────

  def choose_manager(membership, team: teams(:design))
    patch "/#{@slug}/admin/teams/#{team.id}",
          params: { team: { name: team.name, active: "1", manager_membership_id: membership&.id.to_s } }
  end

  def edit_design = get("/#{@slug}/admin/teams/#{teams(:design).id}/edit")

  test "an HR admin chosen as manager keeps their role and the form explains it" do
    choose_manager company_memberships(:hr_a)
    assert_equal "hr_admin", company_memberships(:hr_a).reload.role

    edit_design
    assert_select "#hr_manager_note", text: /Hana HR is an HR admin, so leave and reviews for this team go to HR, and the team shows under the owner on the organogram\. Choose a team manager to change this\./
    assert_select "select[name='team[manager_membership_id]'] option[selected]", text: /Hana HR/
    assert_nil teams(:design).manager, "who approves things must not change"
  end

  test "a super admin chosen as manager gets the same message" do
    choose_manager company_memberships(:admin_a)
    edit_design
    assert_select "#hr_manager_note", text: /Sam Super is a super admin, so leave/
  end

  test "choosing a team manager, or none, clears the message" do
    choose_manager company_memberships(:hr_a)
    choose_manager company_memberships(:emp_other_team)
    edit_design
    assert_select "#hr_manager_note", 0
    assert_nil company_memberships(:hr_a).reload.team_id
    assert_equal users(:emp_other_team), teams(:design).manager

    choose_manager company_memberships(:hr_a)
    choose_manager nil
    edit_design
    assert_select "#hr_manager_note", 0
    assert_equal "hr_admin", company_memberships(:hr_a).reload.role
  end

  test "a team with a real team manager shows no message" do
    get "/#{@slug}/admin/teams/#{teams(:production).id}/edit"
    assert_select "#hr_manager_note", 0
  end
end
