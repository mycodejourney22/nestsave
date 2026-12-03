require "test_helper"

# Confidentiality is the hard rule: these tests cover who can reach what.
class PerformanceReviewsAuthorizationTest < ActionDispatch::IntegrationTest
  FULL_SCORES = { "quality" => "4", "productivity" => "3", "reliability" => "4",
                  "teamwork" => "4", "client_handling" => "3", "initiative" => "4" }.freeze

  setup do
    Rack::Attack.reset!
    @slug  = companies(:studio_a).slug
    @cycle = review_cycles(:a_2026)
    PerformanceReviews::OpenCycleService.call(cycle: @cycle, user: users(:hr_a))

    @james_review   = review_for(:emp_a1)
    @manager_review = review_for(:manager_a)
    @hr_review      = review_for(:hr_a)
    # Michael's team has no manager so the cycle skipped him; HR added one manually.
    @other_team_review = @cycle.performance_reviews.create!(company: companies(:studio_a),
                                                            employee_profile: employee_profiles(:emp_other_team))
    @b_review = performance_reviews(:b_2026)
  end

  def review_for(key)
    @cycle.performance_reviews.find_by!(employee_profile: employee_profiles(key))
  end

  def assert_denied
    assert_response :redirect
    assert_redirected_to root_path
  end

  # Every review route, for the given review.
  def every_review_route(review)
    cycle = review.review_cycle
    [
      [:get,    "/#{@slug}/admin/review_cycles"],
      [:get,    "/#{@slug}/admin/review_cycles/new"],
      [:post,   "/#{@slug}/admin/review_cycles", { review_cycle: { name: "X" } }],
      [:get,    "/#{@slug}/admin/review_cycles/#{cycle.id}"],
      [:get,    "/#{@slug}/admin/review_cycles/#{cycle.id}/export.csv"],
      [:patch,  "/#{@slug}/admin/review_cycles/#{cycle.id}/open"],
      [:patch,  "/#{@slug}/admin/review_cycles/#{cycle.id}/close"],
      [:post,   "/#{@slug}/admin/review_cycles/#{cycle.id}/hiring_needs", { hiring_need: { role_title: "X", reason: "growth" } }],
      [:get,    "/#{@slug}/admin/performance_reviews/#{review.id}"],
      [:get,    "/#{@slug}/admin/performance_reviews/#{review.id}/edit"],
      [:patch,  "/#{@slug}/admin/performance_reviews/#{review.id}", { performance_review: { strengths: "x" } }],
      [:patch,  "/#{@slug}/admin/performance_reviews/#{review.id}/submit"],
      [:patch,  "/#{@slug}/admin/performance_reviews/#{review.id}/sign_off"],
      [:patch,  "/#{@slug}/admin/performance_reviews/#{review.id}/reopen", { note: "x" }],
      [:patch,  "/#{@slug}/admin/performance_reviews/#{review.id}/update_follow_up", { performance_review: { follow_up: "x" } }],
      [:patch,  "/#{@slug}/admin/performance_reviews/#{review.id}/remind"],
      [:get,    "/#{@slug}/manager/performance_reviews"],
      [:get,    "/#{@slug}/manager/performance_reviews/#{review.id}/edit"],
      [:patch,  "/#{@slug}/manager/performance_reviews/#{review.id}", { performance_review: { strengths: "x" } }],
      [:patch,  "/#{@slug}/manager/performance_reviews/#{review.id}/submit"]
    ]
  end

  # ── Employees ──────────────────────────────────────────────────

  test "an employee is denied on every review route, including their own review" do
    sign_in users(:emp_a1)
    [@james_review, @manager_review].each do |review|
      every_review_route(review).each do |verb, path, params|
        send(verb, path, params: params || {})
        assert_denied
        assert_no_match(/Sharp|Company B secret/, response.body, "#{verb} #{path}")
      end
    end
    assert_nil ReviewCycle.find_by(name: "X")
    assert_nil @james_review.reload.strengths
    assert_equal 0, HiringNeed.count
  end

  test "an employee sees no trace of performance reviews in the UI" do
    sign_in users(:emp_a1)
    get "/#{@slug}/employee/dashboard"
    assert_response :success
    assert_no_match(/performance review/i, response.body)
    assert_no_match(/Reviews to complete/, response.body)
    assert_no_match(%r{/performance_reviews|/review_cycles}, response.body)
  end

  # ── Team managers ──────────────────────────────────────────────

  test "a manager sees and edits only their own team's reviews" do
    sign_in users(:manager_a)
    get "/#{@slug}/manager/performance_reviews"
    assert_response :success
    assert_match "James Miller", response.body
    assert_match "Lucy Park",    response.body
    assert_no_match "Michael Obi", response.body   # other team
    assert_no_match "Hana HR",     response.body
    assert_match "Only you and HR can see them", response.body

    get "/#{@slug}/manager/performance_reviews/#{@james_review.id}/edit"
    assert_response :success
    assert_match "It is never shown to the employee", response.body
  end

  test "a manager can't open a review for someone outside their team" do
    sign_in users(:manager_a)
    get "/#{@slug}/manager/performance_reviews/#{@other_team_review.id}/edit"
    assert_denied
    patch "/#{@slug}/manager/performance_reviews/#{@other_team_review.id}", params: { performance_review: { strengths: "x" } }
    assert_denied
    assert_nil @other_team_review.reload.strengths
  end

  test "a manager can't review themselves or see HR reviews" do
    sign_in users(:manager_a)
    [@manager_review, @hr_review].each do |review|
      get "/#{@slug}/manager/performance_reviews/#{review.id}/edit"
      assert_denied
      patch "/#{@slug}/manager/performance_reviews/#{review.id}", params: { performance_review: { strengths: "self" } }
      assert_denied
      assert_nil review.reload.strengths
    end
  end

  test "a manager can't sign off, see the cycle overview or the profile tab" do
    sign_in users(:manager_a)
    get "/#{@slug}/admin/review_cycles/#{@cycle.id}"
    assert_denied
    get "/#{@slug}/admin/review_cycles/#{@cycle.id}/export.csv"
    assert_denied
    patch "/#{@slug}/admin/performance_reviews/#{@james_review.id}/sign_off"
    assert_denied
    get "/#{@slug}/admin/employee_profiles/#{employee_profiles(:emp_a1).id}?tab=performance"
    assert_denied
  end

  test "a manager saves a draft, then submits a complete review" do
    sign_in users(:manager_a)
    patch "/#{@slug}/manager/performance_reviews/#{@james_review.id}",
          params: { performance_review: { scores: FULL_SCORES.except("initiative"), strengths: "Sharp shoots" } }
    assert_redirected_to "/#{@slug}/manager/performance_reviews/#{@james_review.id}/edit"
    assert @james_review.reload.draft?

    patch "/#{@slug}/manager/performance_reviews/#{@james_review.id}/submit",
          params: { performance_review: { recommendation: "train", weaknesses: "Turnaround", justification: "Video gap" } }
    assert_response :unprocessable_entity
    assert @james_review.reload.draft?

    patch "/#{@slug}/manager/performance_reviews/#{@james_review.id}/submit",
          params: { performance_review: { scores: FULL_SCORES, training_needed: "Video course" } }
    assert_redirected_to "/#{@slug}/manager/performance_reviews"
    assert @james_review.reload.submitted?
    assert_equal BigDecimal("3.67"), @james_review.overall_score

    # Submitted reviews are read-only for the manager.
    patch "/#{@slug}/manager/performance_reviews/#{@james_review.id}", params: { performance_review: { strengths: "changed" } }
    assert_denied
    assert_equal "Sharp shoots", @james_review.reload.strengths
  end

  # ── HR ─────────────────────────────────────────────────────────

  test "HR sees the overview, exports and the profile history" do
    sign_in users(:hr_a)
    get "/#{@slug}/admin/review_cycles/#{@cycle.id}"
    assert_response :success
    assert_match "Staff in this cycle", response.body
    assert_match "James Miller", response.body

    get "/#{@slug}/admin/review_cycles/#{@cycle.id}/export.csv"
    assert_response :success
    assert_equal "text/csv", response.media_type

    get "/#{@slug}/admin/employee_profiles/#{employee_profiles(:emp_a1).id}?tab=performance"
    assert_response :success
    assert_match "Review history", response.body
    assert_match "Work on turnaround times.", response.body
  end

  test "HR pages render: index redirect, new cycle, review detail, closed cycle and dashboard" do
    sign_in users(:hr_a)
    get "/#{@slug}/admin/review_cycles"
    assert_redirected_to "/#{@slug}/admin/review_cycles/#{@cycle.id}"
    get "/#{@slug}/admin/review_cycles/new"
    assert_response :success
    get "/#{@slug}/admin/review_cycles/#{review_cycles(:a_2025).id}"
    assert_response :success
    get "/#{@slug}/admin/performance_reviews/#{performance_reviews(:a1_2025).id}"
    assert_response :success
    assert_match "Reliable on set.", response.body

    post "/#{@slug}/admin/review_cycles",
         params: { review_cycle: { name: "2027 Year-end", period_start: "2027-01-01", period_end: "2027-12-31", manager_due_on: "2027-12-18" } }
    created = ReviewCycle.find_by!(company: companies(:studio_a), name: "2027 Year-end")
    assert created.draft?

    # Submitted review shows up in the dashboard's pending actions.
    review = review_for(:emp_a1)
    PerformanceReviews::SaveDraftService.call(review: review, user: users(:manager_a),
      params: { scores: FULL_SCORES, strengths: "s", weaknesses: "w", recommendation: "retain", justification: "j" })
    PerformanceReviews::SubmitService.call(review: review, user: users(:manager_a))
    get "/#{@slug}/admin/dashboard"
    assert_response :success
    assert_match "Performance review awaiting sign-off", response.body

    patch "/#{@slug}/admin/performance_reviews/#{review.id}/sign_off"
    assert review.reload.signed_off?
  end

  test "HR writes a manager's review but can't open their own" do
    sign_in users(:hr_a)
    get "/#{@slug}/admin/performance_reviews/#{@manager_review.id}/edit"
    assert_response :success

    get "/#{@slug}/admin/performance_reviews/#{@hr_review.id}"
    assert_denied
    get "/#{@slug}/admin/performance_reviews/#{@hr_review.id}/edit"
    assert_denied

    # ...but the other HR user (super admin) can.
    sign_out :user
    sign_in users(:admin_a)
    get "/#{@slug}/admin/performance_reviews/#{@hr_review.id}/edit"
    assert_response :success
  end

  test "HR can't edit a team member's review (the manager writes it)" do
    sign_in users(:hr_a)
    get "/#{@slug}/admin/performance_reviews/#{@james_review.id}/edit"
    assert_denied
  end

  test "HR signs off and adds a follow-up; a signed-off review stays locked" do
    review = performance_reviews(:a1_2025)
    sign_in users(:hr_a)
    patch "/#{@slug}/admin/performance_reviews/#{review.id}/update_follow_up",
          params: { performance_review: { follow_up: "Course completed Mar 2027" } }
    assert_redirected_to "/#{@slug}/admin/performance_reviews/#{review.id}"
    assert_equal "Course completed Mar 2027", review.reload.follow_up

    patch "/#{@slug}/admin/performance_reviews/#{review.id}", params: { performance_review: { strengths: "changed" } }
    assert_denied
    assert_equal "Reliable on set.", review.reload.strengths
  end

  test "company A's HR can't see company B's reviews or cycles" do
    sign_in users(:hr_a)
    get "/#{@slug}/admin/performance_reviews/#{@b_review.id}"
    assert_denied
    get "/#{@slug}/admin/review_cycles/#{@b_review.review_cycle_id}"
    assert_denied
    patch "/#{@slug}/admin/performance_reviews/#{@b_review.id}/update_follow_up",
          params: { performance_review: { follow_up: "x" } }
    assert_denied

    get "/studio-b/admin/performance_reviews/#{@b_review.id}"
    assert_denied
    assert_nil @b_review.reload.follow_up
  end
end
