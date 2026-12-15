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
end
