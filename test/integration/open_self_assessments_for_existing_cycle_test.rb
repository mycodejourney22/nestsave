require "test_helper"

# A cycle opened before self-assessments existed: HR opens them without
# touching the managers' reviews.
class OpenSelfAssessmentsForExistingCycleTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper
  include SelfAssessmentTestHelper

  setup do
    Rack::Attack.reset!
    travel_to Time.zone.local(2026, 12, 13, 10)
    @slug  = companies(:studio_a).slug
    @cycle = open_cycle!
    # As it was before the feature: reviews exist, self-assessments don't.
    SelfAssessment.where(review_cycle: @cycle).delete_all
    Notification.where(event: SelfAssessments::Notifier::EMPLOYEE_EVENTS).delete_all

    @review = @cycle.performance_reviews.find_by!(employee_profile: employee_profiles(:emp_a1))
    PerformanceReviews::SaveDraftService.call(review: @review, user: users(:manager_a),
      params: { scores: PerformanceReview::CRITERION_KEYS.index_with { 3 }, strengths: "Sharp shoots",
                weaknesses: "w", recommendation: "retain", justification: "j" })
    assert PerformanceReviews::SubmitService.call(review: @review, user: users(:manager_a)).success?
  end

  teardown { travel_back }

  def path(cycle = @cycle) = "/#{@slug}/admin/review_cycles/#{cycle.id}/open_self_assessments"

  def active_count
    EmployeeProfile.kept.joins(:company_membership)
                   .where(company_memberships: { company_id: companies(:studio_a).id, status: "active", deleted_at: nil }).count
  end

  test "HR sees the prompt and opens self-assessments for every active employee" do
    sign_in users(:hr_a)
    get "/#{@slug}/admin/review_cycles/#{@cycle.id}"
    assert_response :success
    assert_match "Self-assessments aren&#39;t open for this cycle yet", response.body

    review_snapshot = @cycle.performance_reviews.order(:id).map { |r| r.attributes.except("updated_at") }

    before_ids = Notification.pluck(:id)
    assert_difference -> { SelfAssessment.where(review_cycle: @cycle).count }, active_count do
      patch path, params: { self_assessment_due_on: "2026-12-17" }
    end
    assert_redirected_to "/#{@slug}/admin/review_cycles/#{@cycle.id}"
    assert_match "staff notified", flash[:notice]

    assert_equal Date.new(2026, 12, 17), @cycle.reload.self_assessment_due_on
    assert_equal Date.new(2026, 12, 19), @cycle.manager_due_on
    assert @cycle.open?

    # Managers' reviews are untouched; the submitted one stays submitted.
    assert_equal review_snapshot, @cycle.performance_reviews.order(:id).map { |r| r.attributes.except("updated_at") }
    assert @review.reload.submitted?
    # Only staff hear about it, and only about their own self-assessment.
    assert_equal ["self_assessment_opened"], Notification.where.not(id: before_ids).distinct.pluck(:event)

    note = Notification.find_by!(user: users(:emp_a1), event: "self_assessment_opened")
    assert_match "Please complete it by 17 Dec 2026", note.body

    # The employee can now start it.
    sign_out :user
    sign_in users(:emp_a1)
    get "/#{@slug}/employee/dashboard"
    assert_match "Your self-assessment is due on 17 Dec 2026", response.body
  end

  test "running it again only adds staff who joined since, and notifies only them" do
    sign_in users(:hr_a)
    patch path, params: { self_assessment_due_on: "2026-12-17" }
    newcomer = add_employees!(1, team: teams(:production)).first

    get "/#{@slug}/admin/review_cycles/#{@cycle.id}"
    assert_match "1 active employee doesn&#39;t have a self-assessment yet", response.body

    before = Notification.where(event: "self_assessment_opened").count
    assert_difference -> { SelfAssessment.where(review_cycle: @cycle).count }, 1 do
      patch path, params: { self_assessment_due_on: "2026-12-17" }
    end
    assert_equal before + 1, Notification.where(event: "self_assessment_opened").count
    assert Notification.exists?(user: newcomer, event: "self_assessment_opened")

    assert_no_difference -> { SelfAssessment.count } do
      patch path, params: { self_assessment_due_on: "2026-12-16" }
    end
    assert_match "Everyone already had a self-assessment", flash[:notice]
    assert_equal Date.new(2026, 12, 16), @cycle.reload.self_assessment_due_on
  end

  test "HR can push the managers' deadline back without reopening any review" do
    sign_in users(:hr_a)
    patch path, params: { self_assessment_due_on: "2026-12-22", manager_due_on: "2027-01-09" }
    assert_match "opened", flash[:notice]
    @cycle.reload
    assert_equal Date.new(2027, 1, 9), @cycle.manager_due_on
    assert_equal Date.new(2026, 12, 22), @cycle.self_assessment_due_on
    assert @review.reload.submitted?
  end

  test "bad dates are refused and nothing is created" do
    sign_in users(:hr_a)
    [{ self_assessment_due_on: "2026-12-12" },                          # in the past
     { self_assessment_due_on: "2026-12-19" },                          # not before the managers' deadline
     { self_assessment_due_on: "" },
     { self_assessment_due_on: "not-a-date" }].each do |params|
      patch path, params: params
      assert_redirected_to "/#{@slug}/admin/review_cycles/#{@cycle.id}"
      assert flash[:alert].present?, params.inspect
    end
    assert_equal 0, SelfAssessment.where(review_cycle: @cycle).count
    assert_equal Date.new(2026, 12, 12), @cycle.reload.self_assessment_due_on
  end

  test "only for open cycles" do
    sign_in users(:hr_a)
    @cycle.update!(status: "closed")
    patch path, params: { self_assessment_due_on: "2026-12-17" }
    assert_denied
    assert_equal 0, SelfAssessment.where(review_cycle: @cycle).count
  end

  test "managers, employees and other companies' HR are denied" do
    [users(:manager_a), users(:emp_a1), users(:hr_b)].each do |user|
      sign_in user
      patch path, params: { self_assessment_due_on: "2026-12-17" }
      assert_response :redirect
      assert_redirected_to root_path
      sign_out :user
    end
    sign_in users(:hr_a)
    patch path(review_cycles(:b_2026)), params: { self_assessment_due_on: "2026-12-17" }
    assert_denied
    assert_equal 0, SelfAssessment.count
  end

  private

  def assert_denied
    assert_response :redirect
    assert_redirected_to root_path
  end
end
