require "test_helper"

# Confidentiality is the hard rule: who can reach which probation screens.
class ProbationsAuthorizationTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper
  include ProbationTestHelper

  setup do
    Rack::Attack.reset!
    @slug = companies(:studio_a).slug
    travel_to Date.new(2026, 12, 10)

    @james     = start_probation!(:emp_a1, starts_on: "2026-09-14")         # Production: Tunde reviews
    @michael   = start_probation!(:emp_other_team, starts_on: "2026-09-14") # Design: no manager, HR reviews
    @tunde     = start_probation!(:manager_a, starts_on: "2026-09-14")      # a manager: HR reviews
    @b         = start_probation!(:emp_b, starts_on: "2026-09-14", user: users(:hr_b))
    @james_m3  = @james.reviews.last
  end

  teardown { travel_back }

  def assert_denied
    assert_response :redirect
    assert_redirected_to root_path
  end

  def every_probation_route(probation)
    review = probation.reviews.last
    [
      [:get,   "/#{@slug}/admin/probations"],
      [:get,   "/#{@slug}/admin/probations.csv"],
      [:get,   "/#{@slug}/admin/probations/new"],
      [:post,  "/#{@slug}/admin/probations", { probation: { employee_profile_id: employee_profiles(:emp_a2).id } }],
      [:get,   "/#{@slug}/admin/probations/#{probation.id}"],
      [:patch, "/#{@slug}/admin/probations/#{probation.id}/extend_probation", { months: 1, reason: "x" }],
      [:patch, "/#{@slug}/admin/probations/#{probation.id}/decide", { outcome: "confirmed", without_final_review: "1" }],
      [:patch, "/#{@slug}/admin/probations/#{probation.id}/cancel", { reason: "x" }],
      [:get,   "/#{@slug}/admin/probation_reviews/#{review.id}"],
      [:get,   "/#{@slug}/admin/probation_reviews/#{review.id}/edit"],
      [:patch, "/#{@slug}/admin/probation_reviews/#{review.id}", { probation_review: { going_well: "x" } }],
      [:patch, "/#{@slug}/admin/probation_reviews/#{review.id}/submit"],
      [:patch, "/#{@slug}/admin/probation_reviews/#{review.id}/acknowledge"],
      [:patch, "/#{@slug}/admin/probation_reviews/#{review.id}/reopen", { note: "x" }],
      [:patch, "/#{@slug}/admin/probation_reviews/#{review.id}/remind"],
      [:get,   "/#{@slug}/manager/probation_reviews"],
      [:get,   "/#{@slug}/manager/probation_reviews/#{review.id}/edit"],
      [:patch, "/#{@slug}/manager/probation_reviews/#{review.id}", { probation_review: { going_well: "x" } }],
      [:patch, "/#{@slug}/manager/probation_reviews/#{review.id}/submit"]
    ]
  end

  # ── Employees ──────────────────────────────────────────────────

  test "an employee is denied on every probation route, including their own" do
    sign_in users(:emp_a1)
    [@james, @michael].each do |probation|
      every_probation_route(probation).each do |verb, path, params|
        send(verb, path, params: params || {})
        assert_denied
      end
    end
    assert @james.reload.open?
    assert_nil @james_m3.reload.going_well
    assert_equal 0, Probation.where(employee_profile: employee_profiles(:emp_a2)).count
  end

  test "an employee sees no trace of probations in the UI" do
    sign_in users(:emp_a1)
    get "/#{@slug}/employee/dashboard"
    assert_response :success
    # The <head> import map lists every Stimulus controller file for all users; the page itself says nothing.
    assert_no_match(/probation/i, response.body.split("</head>", 2).last)
  end

  # ── Team managers ──────────────────────────────────────────────

  test "a manager sees and writes their own team's reviews" do
    sign_in users(:manager_a)
    get "/#{@slug}/manager/probation_reviews"
    assert_response :success
    assert_match "James Miller", response.body
    assert_no_match "Michael Obi", response.body
    assert_no_match %r{text-gray-900">Tunde Manager</p>}, response.body # nobody reviews themselves

    get "/#{@slug}/manager/probation_reviews/#{@james_m3.id}/edit"
    assert_response :success
    assert_match "Only you and HR can see this review", response.body
    assert_match "Final review · month 3 of 3", response.body

    patch "/#{@slug}/manager/probation_reviews/#{@james_m3.id}/submit",
          params: { probation_review: complete_review_params(final: true) }
    assert_redirected_to "/#{@slug}/manager/probation_reviews"
    assert @james_m3.reload.submitted?
    assert_equal users(:manager_a).id, @james_m3.reviewer_id
  end

  test "the manager's sidebar shows probation reviews with a count" do
    sign_in users(:manager_a)
    get "/#{@slug}/manager/probation_reviews"
    # James's month 1 and 2 reviews are overdue and his final review is open now.
    assert_select "a[href='/#{@slug}/manager/probation_reviews']", text: /Probation reviews\s*3/
    assert_select "a[href='/#{@slug}/admin/probations']", count: 0
  end

  test "a manager can't open a review for someone outside their team or for themselves" do
    sign_in users(:manager_a)
    [@michael.reviews.last, @tunde.reviews.last, @b.reviews.last].each do |review|
      get "/#{@slug}/manager/probation_reviews/#{review.id}/edit"
      assert_denied
      patch "/#{@slug}/manager/probation_reviews/#{review.id}", params: { probation_review: { going_well: "self" } }
      assert_denied
      assert_nil review.reload.going_well
    end
  end

  test "a manager can't extend, decide, cancel or acknowledge" do
    travel_to(Date.new(2026, 12, 10)) { submit_review!(@james_m3, user: users(:manager_a)) }
    sign_in users(:manager_a)
    patch "/#{@slug}/admin/probations/#{@james.id}/extend_probation", params: { months: 1, reason: "x" }
    assert_denied
    patch "/#{@slug}/admin/probations/#{@james.id}/decide", params: { outcome: "confirmed" }
    assert_denied
    patch "/#{@slug}/admin/probations/#{@james.id}/cancel", params: { reason: "x" }
    assert_denied
    patch "/#{@slug}/admin/probation_reviews/#{@james_m3.id}/acknowledge"
    assert_denied
    get "/#{@slug}/admin/probations/#{@james.id}"
    assert_denied

    assert @james.reload.in_progress?
    assert_equal 0, @james.extensions.count
    assert @james_m3.reload.unread_by_hr?
  end

  # ── HR ─────────────────────────────────────────────────────────

  test "HR sees every probation, writes reviews nobody else can, and decides" do
    sign_in users(:hr_a)
    get "/#{@slug}/admin/probations?tab=open"
    assert_response :success
    %w[James\ Miller Michael\ Obi Tunde\ Manager].each { |n| assert_match n, response.body }
    assert_no_match "Ben Employee", response.body
    assert_select "a[href='/#{@slug}/admin/probations']", text: /Probations/

    # Michael (no manager) and Tunde (a manager) are reviewed by HR.
    [@michael, @tunde].each do |p|
      get "/#{@slug}/admin/probation_reviews/#{p.reviews.last.id}/edit"
      assert_response :success
    end
    get "/#{@slug}/admin/probation_reviews/#{@james_m3.id}/edit"
    assert_denied # HR does not write reviews a manager is due to write

    get "/#{@slug}/admin/probations/#{@james.id}"
    assert_response :success
    assert_match "Decide the outcome", response.body

    patch "/#{@slug}/admin/probations/#{@james.id}/extend_probation", params: { months: 2, reason: "Timekeeping" }
    assert_redirected_to "/#{@slug}/admin/probations/#{@james.id}"
    assert_equal Date.new(2027, 2, 14), @james.reload.ends_on

    patch "/#{@slug}/admin/probations/#{@michael.id}/decide", params: { outcome: "not_confirmed", note: "Missed shoots" }
    assert @michael.reload.not_confirmed?

    get "/#{@slug}/admin/probations.csv"
    assert_response :success
    assert_match "James Miller", response.body
    assert_match "Extended (months)", response.body
  end

  test "every HR screen renders, including tabs, a read-only review and an extended probation" do
    submit_review!(@james_m3, user: users(:manager_a), recommendation: "extend", recommended_extension_months: "2",
                   progress: "some_concerns", concerns: "Late three times")
    Probations::ExtendService.call(probation: @james, user: users(:hr_a), months: 2, reason: "Timekeeping")
    Probations::DecideService.call(probation: @michael, user: users(:hr_a), outcome: "not_confirmed", note: "x")
    sign_in users(:hr_a)

    get "/#{@slug}/admin/probations?tab=needs_action"
    assert_response :success
    assert_match "New report", response.body
    assert_match "Extended +2m", response.body
    get "/#{@slug}/admin/probations?tab=completed"
    assert_response :success
    assert_match "Not confirmed", response.body
    get "/#{@slug}/admin/probations?tab=open&team_id=none"
    assert_response :success

    get "/#{@slug}/admin/probation_reviews/#{@james_m3.id}"
    assert_response :success
    assert_match "Late three times", response.body
    assert_match "Mark as read", response.body

    get "/#{@slug}/admin/probations/#{@james.id}"
    assert_response :success
    assert_match "Ratings over time", response.body
    assert_match "Timekeeping", response.body
    assert_match "Already extended by 2 months", response.body

    patch "/#{@slug}/admin/probation_reviews/#{@james_m3.id}/acknowledge"
    assert_not @james_m3.reload.unread_by_hr?

    get "/#{@slug}/admin/probations/#{@michael.id}"
    assert_response :success
    assert_match "Outcome", response.body
    assert_no_match "Decide the outcome", response.body
  end

  test "HR can't see or act on their own probation" do
    own = start_probation!(:hr_a, starts_on: "2026-09-14", user: users(:admin_a))
    sign_in users(:hr_a)
    get "/#{@slug}/admin/probations/#{own.id}"
    assert_denied
    patch "/#{@slug}/admin/probations/#{own.id}/decide", params: { outcome: "confirmed", without_final_review: "1" }
    assert_denied
    assert own.reload.open?
  end

  test "company A's HR can't see company B's probations" do
    sign_in users(:hr_a)
    get "/#{@slug}/admin/probations/#{@b.id}"
    assert_denied
    get "/#{@slug}/admin/probation_reviews/#{@b.reviews.first.id}"
    assert_denied
    patch "/#{@slug}/admin/probations/#{@b.id}/cancel", params: { reason: "x" }
    assert_denied
    assert @b.reload.open?
  end

  test "the employee profile has an HR-only Probation tab" do
    sign_in users(:hr_a)
    get "/#{@slug}/admin/employee_profiles/#{employee_profiles(:emp_a1).id}?tab=probation"
    assert_response :success
    assert_match "Decide the outcome", response.body

    get "/#{@slug}/admin/employee_profiles/#{employee_profiles(:emp_a2).id}?tab=probation"
    assert_response :success
    assert_match "No probation", response.body
    assert_match "Start probation", response.body
  end

  test "HR starts a probation by hand" do
    sign_in users(:hr_a)
    get "/#{@slug}/admin/probations/new?employee_profile_id=#{employee_profiles(:emp_a2).id}"
    assert_response :success
    post "/#{@slug}/admin/probations", params: { probation: { employee_profile_id: employee_profiles(:emp_a2).id, starts_on: "2026-12-01" } }
    probation = Probation.find_by!(employee_profile: employee_profiles(:emp_a2))
    assert_redirected_to "/#{@slug}/admin/probations/#{probation.id}"
    assert_equal Date.new(2026, 12, 1), probation.starts_on
  end

  test "the HR dashboard lists overdue probation reviews" do
    sign_in users(:hr_a)
    get "/#{@slug}/admin/dashboard"
    assert_response :success
    assert_match "Probation review overdue", response.body
    assert_match "Probation decision due", response.body
  end

  # ── View as ────────────────────────────────────────────────────

  test "a super admin previewing as a manager sees only that team's reviews" do
    sign_in users(:admin_a)
    post "/#{@slug}/view_as", params: { role: "team_manager" } # previews the first team: Design
    get "/#{@slug}/manager/probation_reviews"
    assert_response :success
    assert_match "Michael Obi", response.body
    assert_no_match "James Miller", response.body
    get "/#{@slug}/admin/probations"
    assert_denied

    post "/#{@slug}/view_as", params: { role: "employee" }
    get "/#{@slug}/manager/probation_reviews"
    assert_denied
  end

  # ── Invite flow ────────────────────────────────────────────────

  def invite(email, type: "full_time", probation: nil)
    params = { full_name: "New Starter", email: email, job_title: "Assistant", team_id: teams(:production).id,
               employment_type: type, employment_start_date: "2027-01-04", initial_salary: "2000" }
    params[:start_probation] = probation unless probation.nil?
    post "/#{@slug}/admin/company_memberships", params: { company_membership: params }
    CompanyMembership.find_by!(invited_email: email).employee_profile
  end

  test "inviting an employee starts a probation unless HR unticks it or they're a contractor" do
    sign_in users(:hr_a)
    get "/#{@slug}/admin/company_memberships/new"
    assert_select "input[type=checkbox][name='company_membership[start_probation]'][checked]"

    ticked = invite("new1@example.com", probation: "1")
    probation = ticked.probations.sole
    assert_equal Date.new(2027, 1, 4), probation.starts_on
    assert_equal 3, probation.reviews.count
    assert probation.reviews.all?(&:upcoming?)

    assert_empty invite("new2@example.com", probation: "0").probations
    assert_empty invite("new3@example.com", type: "contractor", probation: "1").probations
  end
end
