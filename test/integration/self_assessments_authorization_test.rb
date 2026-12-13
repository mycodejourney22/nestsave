require "test_helper"

# Who can reach which self-assessment, and that the manager's review never
# leaks onto an employee page.
class SelfAssessmentsAuthorizationTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper
  include SelfAssessmentTestHelper

  setup do
    Rack::Attack.reset!
    @slug  = companies(:studio_a).slug
    @cycle = open_cycle!
    @james = self_assessment_for(:emp_a1)
    @lucy  = self_assessment_for(:emp_a2)
    @michael = self_assessment_for(:emp_other_team)
    @tunde = self_assessment_for(:manager_a)
  end

  def assert_denied
    assert_response :redirect
    assert_redirected_to root_path
  end

  def employee_routes(sa)
    base = "/#{@slug}/employee/self_assessments/#{sa.id}"
    [[:get, base], [:get, "#{base}/edit"], [:patch, base, { self_assessment: { goals: "hacked" } }],
     [:patch, "#{base}/submit", { company_feedback: COMPANY_FEEDBACK }]]
  end

  # A submitted manager review for James, so there's something to leak.
  def submit_james_review!
    review = @cycle.performance_reviews.find_by!(employee_profile: employee_profiles(:emp_a1))
    PerformanceReviews::SaveDraftService.call(review: review, user: users(:manager_a),
      params: { scores: PerformanceReview::CRITERION_KEYS.index_with { 2 }, strengths: "Sharp shoots",
                weaknesses: "Turnaround secret", recommendation: "performance_plan", justification: "Confidential reason" })
    assert PerformanceReviews::SubmitService.call(review: review, user: users(:manager_a)).success?
    review
  end

  # ── Employees ──────────────────────────────────────────────────

  test "an employee fills in their own over several steps and submits it" do
    sign_in users(:emp_a1)
    get "/#{@slug}/employee/self_assessments"
    assert_response :success
    assert_match "Start your self-assessment", response.body

    get "/#{@slug}/employee/self_assessments/#{@james.id}/edit"
    assert_response :success
    assert_match SelfAssessment::Questions::PRIVACY_NOTICE, CGI.unescapeHTML(response.body)

    patch "/#{@slug}/employee/self_assessments/#{@james.id}?step=1",
          params: { step: 1, go_to: 2, self_assessment: REQUIRED_ANSWERS.slice("proudest_work", "biggest_challenge").merge("scores" => SCORES) }
    assert_redirected_to "/#{@slug}/employee/self_assessments/#{@james.id}/edit?step=2"
    assert @james.reload.draft?

    (2..5).each do |step|
      get "/#{@slug}/employee/self_assessments/#{@james.id}/edit?step=#{step}"
      assert_response :success
    end
    get "/#{@slug}/employee/self_assessments/#{@james.id}/edit?step=3"
    assert_match SelfAssessment::Questions::HR_ONLY_NOTICE, CGI.unescapeHTML(response.body)

    # Missing answers: nothing is submitted, the company answers are shown again, nothing is stored.
    patch "/#{@slug}/employee/self_assessments/#{@james.id}/submit", params: { company_feedback: COMPANY_FEEDBACK }
    assert_response :unprocessable_entity
    assert_match "Great team", response.body
    assert_equal 0, CompanyFeedbackResponse.count

    patch "/#{@slug}/employee/self_assessments/#{@james.id}", params: { step: 2, self_assessment: REQUIRED_ANSWERS.except("proudest_work", "biggest_challenge") }
    patch "/#{@slug}/employee/self_assessments/#{@james.id}/submit", params: { company_feedback: COMPANY_FEEDBACK }
    assert_redirected_to "/#{@slug}/employee/self_assessments/#{@james.id}"
    assert @james.reload.submitted?
    assert_equal 1, CompanyFeedbackResponse.count

    follow_redirect!
    assert_response :success
    assert_match "You sent your company feedback anonymously", response.body
    assert_no_match "Great team", response.body

    # Read-only now.
    patch "/#{@slug}/employee/self_assessments/#{@james.id}", params: { self_assessment: { goals: "changed" } }
    assert_denied
    assert_equal "Learn video editing; lead a shoot", @james.reload.goals
    get "/#{@slug}/employee/self_assessments/#{@james.id}/edit"
    assert_redirected_to "/#{@slug}/employee/self_assessments/#{@james.id}"
  end

  test "an employee can't view or edit anyone else's self-assessment" do
    complete!(@lucy)
    sign_in users(:emp_a1)
    [@lucy, @michael, @tunde].each do |other|
      employee_routes(other).each do |verb, path, params|
        send(verb, path, params: params || {})
        assert_denied
        assert_no_match(/Learn video editing/, response.body)
      end
    end
    assert_equal "Learn video editing; lead a shoot", @lucy.reload.goals
    assert_nil @tunde.reload.goals
    assert_equal 0, CompanyFeedbackResponse.count
  end

  test "employees can't reach manager or HR self-assessment pages, or company feedback" do
    complete!(@lucy)
    sign_in users(:emp_a1)
    [[:get, "/#{@slug}/manager/self_assessments"], [:get, "/#{@slug}/manager/self_assessments/#{@lucy.id}"],
     [:get, "/#{@slug}/admin/self_assessments/#{@lucy.id}"], [:patch, "/#{@slug}/admin/self_assessments/#{@lucy.id}/reopen", { note: "x" }],
     [:get, "/#{@slug}/admin/review_cycles/#{@cycle.id}/company_feedback"],
     [:get, "/#{@slug}/admin/review_cycles/#{@cycle.id}/company_feedback.csv"]].each do |verb, path, params|
      send(verb, path, params: params || {})
      assert_denied
    end
    assert @lucy.reload.submitted?
  end

  test "no employee page shows any trace of the manager's performance review" do
    submit_james_review!
    complete!(@james)
    sign_in users(:emp_a1)

    pages = ["/#{@slug}/employee/dashboard", "/#{@slug}/employee/self_assessments",
             "/#{@slug}/employee/self_assessments/#{@james.id}", "/#{@slug}/employee/notifications"]
    pages.each do |path|
      get path
      assert_response :success, path
      assert_no_match(/performance review|performance_reviews|review_cycles|Sharp shoots|Turnaround secret|Confidential reason|Performance plan/i,
                      response.body, path)
    end

    SelfAssessments::ReopenService.call(self_assessment: @james.reload, user: users(:hr_a), note: "More detail please")
    (1..5).each do |step|
      get "/#{@slug}/employee/self_assessments/#{@james.id}/edit?step=#{step}"
      assert_response :success
      assert_no_match(/performance review|performance_reviews|review_cycles|Sharp shoots|Turnaround secret|Confidential reason/i, response.body)
    end
  end

  test "the employee dashboard shows the self-assessment card until it's submitted" do
    sign_in users(:emp_a1)
    get "/#{@slug}/employee/dashboard"
    assert_match "Your self-assessment is due on 12 Dec 2026", response.body
    complete!(@james)
    get "/#{@slug}/employee/dashboard"
    assert_no_match "Your self-assessment is due on", response.body
  end

  # ── Managers ───────────────────────────────────────────────────

  test "a manager sees their team's submitted self-assessments, sections 1, 2 and 5 only" do
    save_draft!(@lucy, "goals" => "Draft goals")
    complete!(@james, "manager_one_thing" => "Give clearer briefs please", "shout_out_reason" => "Helped me a lot")
    sign_in users(:manager_a)

    get "/#{@slug}/manager/self_assessments"
    assert_response :success
    assert_match "James Miller", response.body
    assert_no_match "Lucy Park", response.body # draft

    get "/#{@slug}/manager/self_assessments/#{@james.id}"
    assert_response :success
    assert_match "Learn video editing", response.body
    assert_match "The spring campaign shoot", response.body
    assert_no_match "Give clearer briefs", response.body
    assert_no_match "Helped me a lot", response.body
    assert_no_match "How well does your manager support you?", response.body
    assert_no_match "Your manager and team", response.body

    get "/#{@slug}/manager/self_assessments/#{@lucy.id}"
    assert_denied
  end

  test "a manager can't see other teams, their own, HR's or the admin view" do
    complete!(@michael)
    complete!(@tunde)
    hr = self_assessment_for(:hr_a)
    complete!(hr)
    complete!(@james)
    sign_in users(:manager_a)
    [@michael, @tunde, hr].each do |sa|
      get "/#{@slug}/manager/self_assessments/#{sa.id}"
      assert_denied
    end
    get "/#{@slug}/admin/self_assessments/#{@james.id}"
    assert_denied
    get "/#{@slug}/admin/review_cycles/#{@cycle.id}/company_feedback"
    assert_denied
    get "/#{@slug}/admin/review_cycles/#{@cycle.id}/company_feedback.csv"
    assert_denied
  end

  test "the manager's review form shows the self-scores and links to the self-assessment" do
    complete!(@james)
    review = @cycle.performance_reviews.find_by!(employee_profile: employee_profiles(:emp_a1))
    sign_in users(:manager_a)
    get "/#{@slug}/manager/performance_reviews/#{review.id}/edit"
    assert_response :success
    assert_match "Self: 4", response.body
    assert_match "Read James Miller&#39;s self-assessment", response.body
    assert_match "/#{@slug}/manager/self_assessments/#{@james.id}", response.body
  end

  # ── HR ─────────────────────────────────────────────────────────

  test "HR sees every section, the overview, the history and can reopen" do
    complete!(@james, "manager_one_thing" => "Give clearer briefs please")
    review = submit_james_review!
    sign_in users(:hr_a)

    get "/#{@slug}/admin/self_assessments/#{@james.id}"
    assert_response :success
    assert_match "Give clearer briefs please", response.body
    assert_match "How well does your manager support you?", response.body

    get "/#{@slug}/admin/review_cycles/#{@cycle.id}"
    assert_response :success
    assert_match "Self-assessments submitted", response.body
    assert_match "Company feedback", response.body

    get "/#{@slug}/admin/employee_profiles/#{employee_profiles(:emp_a1).id}?tab=performance"
    assert_response :success
    assert_match "Self-assessment history", response.body
    assert_match "Self: 4", response.body
    assert_match "bg-amber-50", response.body # manager 2 vs self 4: gap highlighted

    patch "/#{@slug}/admin/self_assessments/#{@james.id}/reopen", params: { note: "Add more on goals" }
    assert @james.reload.draft?
    assert review.reload.submitted?, "the manager's review is untouched"
  end

  test "HR sees company feedback only as totals, and only with 5+ responses" do
    sign_in users(:hr_a)
    get "/#{@slug}/admin/review_cycles/#{@cycle.id}/company_feedback"
    assert_response :success
    assert_match "Not enough responses to protect anonymity", response.body
    get "/#{@slug}/admin/review_cycles/#{@cycle.id}/company_feedback.csv"
    assert_redirected_to "/#{@slug}/admin/review_cycles/#{@cycle.id}/company_feedback"

    add_employees!(3, team: teams(:production))
    SelfAssessments::OpenService.call(cycle: @cycle)
    submit_feedback_for_team!(@cycle, teams(:production))

    get "/#{@slug}/admin/review_cycles/#{@cycle.id}/company_feedback"
    assert_response :success
    assert_match "eNPS", response.body
    assert_match "Comment 0", response.body
    assert_no_match "James Miller", response.body
    # Design has no responses, Production has 6, no-team 0: but one team alone is just the total.
    get "/#{@slug}/admin/review_cycles/#{@cycle.id}/company_feedback", params: { team_id: teams(:design).id }
    assert_match "Not enough responses to protect anonymity", response.body

    get "/#{@slug}/admin/review_cycles/#{@cycle.id}/company_feedback.csv"
    assert_response :success
    header = CSV.parse(response.body).first
    assert_equal CompanyFeedbackResponse::FIELDS.map { |f| SelfAssessment::Questions.label(f) }, header,
                 "only the anonymous answers: no team, name or date columns"
    assert_equal 7, response.body.lines.size

    get "/#{@slug}/admin/review_cycles/new"
    assert_match "Self-assessments due", response.body
  end

  test "company A's HR can't see company B's self-assessments or feedback" do
    b_cycle = review_cycles(:b_2026)
    SelfAssessments::OpenService.call(cycle: b_cycle)
    b_sa = b_cycle.self_assessments.find_by!(employee_profile: employee_profiles(:emp_b))
    sign_in users(:hr_a)

    get "/#{@slug}/admin/self_assessments/#{b_sa.id}"
    assert_denied
    patch "/#{@slug}/admin/self_assessments/#{b_sa.id}/reopen", params: { note: "x" }
    assert_denied
    get "/#{@slug}/admin/review_cycles/#{b_cycle.id}/company_feedback"
    assert_denied
    get "/studio-b/admin/self_assessments/#{b_sa.id}"
    assert_denied
    get "/studio-b/admin/review_cycles/#{b_cycle.id}/company_feedback"
    assert_denied
  end
end
