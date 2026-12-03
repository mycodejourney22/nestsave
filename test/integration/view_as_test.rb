require "test_helper"

# Super admin "View as" role preview: session only, never written to the DB,
# and every layer (controllers, sidebar, Pundit, services) sees the preview.
class ViewAsTest < ActionDispatch::IntegrationTest
  setup do
    Rack::Attack.reset!
    @slug       = companies(:studio_a).slug
    @admin      = users(:admin_a)
    @membership = company_memberships(:admin_a)
    @cycle      = review_cycles(:a_2026)
    PerformanceReviews::OpenCycleService.call(cycle: @cycle, user: users(:hr_a))
    @james_review = @cycle.performance_reviews.find_by!(employee_profile: employee_profiles(:emp_a1))
    # Design (first team by name) has no manager, so the cycle skipped Michael; add his review.
    @michael_review = @cycle.performance_reviews.create!(company: companies(:studio_a),
                                                         employee_profile: employee_profiles(:emp_other_team))
  end

  def view_as(role)
    post "/#{@slug}/view_as", params: { role: role }
  end

  def back_to_super_admin
    delete "/#{@slug}/view_as"
  end

  def assert_denied
    assert_redirected_to root_path
  end

  # ── Switching ──────────────────────────────────────────────────

  test "super admin sees the switcher and no banner by default" do
    sign_in @admin
    get "/#{@slug}/admin/dashboard"
    assert_response :success
    assert_match "View as", response.body
    assert_no_match "Viewing as", response.body
    assert_match "Team manager<span class=\"text-white/40\"> · Design", response.body
  end

  test "as HR admin: HR pages work, super-admin-only items disappear, banner shows" do
    sign_in @admin
    view_as "hr_admin"
    assert_redirected_to "/#{@slug}/admin/dashboard"
    assert_equal({ "company_id" => companies(:studio_a).id, "user_id" => @admin.id, "role" => "hr_admin" },
                 session[:view_as].to_h)

    follow_redirect!
    assert_response :success
    assert_match "Viewing as HR admin.", response.body
    assert_match "Anything you submit is saved under your own account", response.body
    assert_no_match "Coming soon", response.body        # super-admin-only "Settings" item
    assert_match "Performance reviews", response.body   # HR sidebar still there
  end

  test "as team manager: manager pages show only the first team's employees" do
    sign_in @admin
    view_as "team_manager"
    assert_redirected_to "/#{@slug}/manager/performance_reviews"
    follow_redirect!
    assert_response :success
    assert_match "Viewing as Team manager (Design).", response.body
    assert_match "Michael Obi", response.body          # Design
    assert_no_match "James Miller", response.body      # Production
    assert_no_match "Lucy Park", response.body

    # HR pages are gone in this view.
    get "/#{@slug}/admin/review_cycles/#{@cycle.id}"
    assert_denied
    # Pundit follows the preview: can't open another team's review.
    get "/#{@slug}/manager/performance_reviews/#{@james_review.id}/edit"
    assert_denied
  end

  test "as employee: admin and manager routes are denied, sidebar is the employee one" do
    sign_in @admin
    view_as "employee"
    assert_redirected_to "/#{@slug}/employee/dashboard"
    follow_redirect!
    assert_response :success
    assert_match "Viewing as Employee.", response.body
    assert_no_match %r{/admin/employee_profiles"}, response.body
    assert_no_match "Performance reviews", response.body
    assert_no_match "Reviews to complete", response.body

    get "/#{@slug}/admin/dashboard"
    assert_denied
    get "/#{@slug}/manager/performance_reviews"
    assert_denied
  end

  test "Pundit follows the preview: as employee a review URL is denied though the real role is super admin" do
    sign_in @admin
    get "/#{@slug}/admin/performance_reviews/#{@james_review.id}"
    assert_response :success

    view_as "employee"
    get "/#{@slug}/admin/performance_reviews/#{@james_review.id}"
    assert_denied
    patch "/#{@slug}/admin/performance_reviews/#{@james_review.id}/remind"
    assert_denied

    # The controller's require_hr! denies first, so check the policy on its own too.
    s = { view_as: { "company_id" => companies(:studio_a).id, "user_id" => @admin.id, "role" => "employee" } }
    preview = ViewAs::EffectiveMembership.call(real_membership: @membership, company: companies(:studio_a), session: s)
    assert PerformanceReviewPolicy.new(@admin, @james_review).show?
    Current.set(membership: preview) do
      assert_not PerformanceReviewPolicy.new(@admin, @james_review).show?
      assert_not PerformanceReviewPolicy.new(@admin, @james_review).remind?
    end
  end

  test "back to super admin restores full access from any preview" do
    sign_in @admin
    %w[hr_admin team_manager employee].each do |role|
      view_as role
      back_to_super_admin
      assert_redirected_to "/#{@slug}/admin/dashboard"
      assert_nil session[:view_as]
      get "/#{@slug}/admin/review_cycles/#{@cycle.id}"
      assert_response :success
      assert_no_match "Viewing as", response.body
    end
  end

  test "the switch back works from the employee view" do
    sign_in @admin
    view_as "employee"
    get "/#{@slug}/employee/dashboard"
    assert_select "form[action='/#{@slug}/view_as'] input[name='_method'][value='delete']"
    back_to_super_admin
    assert_nil session[:view_as]
  end

  # ── Who can use it ─────────────────────────────────────────────

  test "HR admins, managers and employees can't use the switcher" do
    %i[hr_a manager_a emp_a1].each do |key|
      sign_in users(key)
      %w[hr_admin team_manager employee].each do |role|
        view_as role
        assert_denied
        assert_nil session[:view_as], "#{key} set a preview"
      end
      back_to_super_admin
      assert_denied
      get "/#{@slug}/employee/dashboard"
      assert_no_match "View as", response.body
      sign_out :user
    end
  end

  test "an invalid role is rejected and clears any preview" do
    sign_in @admin
    view_as "hr_admin"
    %w[super_admin owner].each do |bad|
      view_as bad
      assert_nil session[:view_as]
      assert_equal "That role can't be previewed.", flash[:alert]
    end
  end

  test "a tampered session with another user's id or a bad role is ignored and cleared" do
    sign_in @admin
    view_as "employee"
    session_hash = session[:view_as].merge("user_id" => users(:hr_a).id)
    real = @membership
    effective = ViewAs::EffectiveMembership.call(real_membership: real, company: companies(:studio_a),
                                                 session: (s = { view_as: session_hash }))
    assert_same real, effective
    assert_nil s[:view_as]

    s = { view_as: { "company_id" => companies(:studio_a).id, "user_id" => @admin.id, "role" => "super_admin" } }
    assert_same real, ViewAs::EffectiveMembership.call(real_membership: real, company: companies(:studio_a), session: s)
    assert_nil s[:view_as]
  end

  test "manager and employee previews explain missing prerequisites" do
    sign_in @admin
    Team.where(company: companies(:studio_a)).update_all(active: false)
    view_as "team_manager"
    assert_equal "Create a team first to preview the manager view.", flash[:alert]
    assert_nil session[:view_as]

    employee_profiles(:admin_a).destroy!
    view_as "employee"
    assert_equal "You don't have an employee profile in this company yet.", flash[:alert]
    assert_nil session[:view_as]
  end

  # ── Scope and safety ───────────────────────────────────────────

  test "a preview set for company A doesn't apply in company B" do
    sign_in @admin
    view_as "employee"
    get "/studio-b/admin/dashboard"
    assert_response :success
    assert_no_match "Viewing as", response.body
    assert_equal "employee", session[:view_as]["role"]   # still there for company A

    get "/#{@slug}/admin/dashboard"
    assert_denied
  end

  test "the real membership row is never changed" do
    sign_in @admin
    %w[hr_admin team_manager employee].each do |role|
      view_as role
      get "/#{@slug}/employee/dashboard"
    end
    @membership.reload
    assert_equal "super_admin", @membership.role
    assert_nil @membership.team_id
  end

  test "the previewed membership is read-only" do
    s = { view_as: { "company_id" => companies(:studio_a).id, "user_id" => @admin.id, "role" => "team_manager" } }
    preview = ViewAs::EffectiveMembership.call(real_membership: @membership, company: companies(:studio_a), session: s)

    assert preview.team_manager?
    assert_equal teams(:design).id, preview.team_id
    assert_not_same @membership, preview
    assert @membership.super_admin?
    assert_raises(ActiveRecord::ReadOnlyRecord) { preview.save! }
    assert_raises(ActiveRecord::ReadOnlyRecord) { preview.update!(status: "suspended") }
    assert_equal "super_admin", @membership.reload.role
  end

  test "a demoted super admin loses the preview on the next request" do
    sign_in @admin
    view_as "employee"
    @membership.update!(role: "hr_admin")
    get "/#{@slug}/admin/dashboard"
    assert_response :success
    assert_no_match "Viewing as", response.body
    assert_nil session[:view_as]
  end

  test "signing out clears the preview" do
    sign_in @admin
    view_as "hr_admin"
    assert session[:view_as].present?
    delete destroy_user_session_path
    assert_nil session[:view_as]
  end

  # ── Actions are real ───────────────────────────────────────────

  test "as manager, saving a review is done as the real user and the self-review rule still applies" do
    own_review = @cycle.performance_reviews.find_by!(employee_profile: employee_profiles(:admin_a))
    employee_profiles(:admin_a).update!(team: teams(:design))

    sign_in @admin
    view_as "team_manager"
    patch "/#{@slug}/manager/performance_reviews/#{@michael_review.id}",
          params: { performance_review: { strengths: "Strong compositions" } }
    assert_redirected_to "/#{@slug}/manager/performance_reviews/#{@michael_review.id}/edit"
    assert_equal @admin.id, @michael_review.reload.reviewer_id

    get "/#{@slug}/manager/performance_reviews/#{own_review.id}/edit"
    assert_denied
  end

  test "services follow the preview: sign-off is refused while previewing as employee" do
    review = @james_review
    PerformanceReviews::SaveDraftService.call(review: review, user: users(:manager_a),
      params: { scores: PerformanceReview::CRITERION_KEYS.index_with { "3" }, strengths: "s", weaknesses: "w",
                recommendation: "retain", justification: "j" })
    PerformanceReviews::SubmitService.call(review: review, user: users(:manager_a))

    s = { view_as: { "company_id" => companies(:studio_a).id, "user_id" => @admin.id, "role" => "employee" } }
    preview = ViewAs::EffectiveMembership.call(real_membership: @membership, company: companies(:studio_a), session: s)
    Current.set(membership: preview) do
      result = PerformanceReviews::SignOffService.call(review: review, user: @admin)
      assert result.failure?
      assert_equal "Only HR can sign off reviews", result.error
      assert_not CompanyPolicy.new(@admin, companies(:studio_a)).update?
    end

    # Without a preview the real super admin can sign off.
    assert CompanyPolicy.new(@admin, companies(:studio_a)).update?
    assert PerformanceReviews::SignOffService.call(review: review, user: @admin).success?
  end
end
