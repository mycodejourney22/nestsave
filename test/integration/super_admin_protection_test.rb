require "test_helper"

# Only a super admin can give or remove the super admin role, or change a super
# admin's status. HR can still manage everyone else.
class SuperAdminProtectionTest < ActionDispatch::IntegrationTest
  setup do
    Rack::Attack.reset!
    @slug   = companies(:studio_a).slug
    @admin  = company_memberships(:admin_a)
    @second = company_memberships(:emp_other_team)
  end

  def member_path(m) = "/#{@slug}/admin/company_memberships/#{m.id}"
  def profile_path(m) = "/#{@slug}/admin/employee_profiles/#{m.employee_profile.id}"
  def update_member(m, **attrs) = patch(member_path(m), params: { company_membership: attrs })

  def assert_unchanged(membership, attrs)
    assert_redirected_to root_path
    assert_equal attrs, membership.reload.slice(*attrs.keys).symbolize_keys
  end

  # Every way HR could take over, whoever is asking.
  def assert_cannot_touch_super_admins(me)
    update_member me, role: "super_admin"
    assert_redirected_to root_path
    update_member company_memberships(:emp_a1), role: "super_admin"
    assert_unchanged company_memberships(:emp_a1), { role: "employee" }
    patch profile_path(company_memberships(:emp_a1)),
          params: { company_membership: { role: "super_admin" }, employee_profile: { job_title: "Sneaky" } }
    assert_unchanged company_memberships(:emp_a1), { role: "employee" }
    assert_not_equal "Sneaky", employee_profiles(:emp_a1).reload.job_title

    @second.update_columns(role: "super_admin")
    get "#{member_path(@second)}/edit"
    assert_redirected_to root_path
    update_member @second, role: "employee"
    assert_unchanged @second, { role: "super_admin" }
    update_member @second, status: "left"
    assert_unchanged @second, { status: "active" }
    patch "#{profile_path(@second)}/deactivate"
    assert_unchanged @second, { status: "active" }
    @second.update_columns(status: "suspended")
    patch "#{profile_path(@second)}/reactivate"
    assert_unchanged @second, { status: "suspended" }
  end

  test "HR can't make, demote, suspend or restore a super admin" do
    sign_in users(:hr_a)
    assert_cannot_touch_super_admins company_memberships(:hr_a)
    assert_equal "hr_admin", company_memberships(:hr_a).reload.role
  end

  test "a super admin previewing as HR can't either" do
    sign_in users(:admin_a)
    post "/#{@slug}/view_as", params: { role: "hr_admin" }
    assert_cannot_touch_super_admins @admin
  end

  test "HR isn't offered the option or the buttons" do
    sign_in users(:hr_a)
    get "#{member_path(company_memberships(:emp_a1))}/edit"
    assert_select "option[value=super_admin]", 0
    get "/#{@slug}/admin/company_memberships"
    assert_select "a[href='#{member_path(@admin)}/edit']", 0
    assert_select "a[href='#{member_path(company_memberships(:emp_a1))}/edit']"
    get profile_path(@admin)
    assert_response :success
    assert_select "form[action='#{profile_path(@admin)}/deactivate']", 0
    get profile_path(company_memberships(:emp_a1))
    assert_select "form[action='#{profile_path(company_memberships(:emp_a1))}/deactivate']"
  end

  test "HR can still change other people's role and status" do
    sign_in users(:hr_a)
    update_member company_memberships(:emp_a1), role: "hr_admin", status: "suspended"
    assert_equal %w[hr_admin suspended], company_memberships(:emp_a1).reload.values_at(:role, :status)
    patch "#{profile_path(company_memberships(:emp_a1))}/reactivate"
    assert company_memberships(:emp_a1).reload.active?
    patch "#{profile_path(company_memberships(:emp_a1))}/deactivate"
    assert company_memberships(:emp_a1).reload.suspended?
  end

  test "a super admin can give and remove the role, and deactivate another super admin" do
    sign_in users(:admin_a)
    get "#{member_path(@second)}/edit"
    assert_select "option[value=super_admin]"
    update_member @second, role: "super_admin"
    assert @second.reload.super_admin?
    patch "#{profile_path(@second)}/deactivate"
    assert @second.reload.suspended?
    patch "#{profile_path(@second)}/reactivate"
    update_member @second, role: "employee"
    assert_equal %w[employee active], @second.reload.values_at(:role, :status)
  end
end
