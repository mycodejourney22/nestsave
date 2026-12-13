require "test_helper"

class PerformanceReviews::ReviewServicesTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper
  include ActiveJob::TestHelper

  FULL_SCORES = { "quality" => 4, "productivity" => 3, "reliability" => 4,
                  "teamwork" => 4, "client_handling" => 3, "initiative" => 4 }.freeze

  setup do
    @company = companies(:studio_a)
    @cycle   = review_cycles(:a_2026)
    @manager = users(:manager_a)
    @hr      = users(:hr_a)
  end

  def open_cycle!
    result = PerformanceReviews::OpenCycleService.call(cycle: @cycle, user: @hr)
    assert result.success?, result.error
    result
  end

  def review_for(profile_key)
    @cycle.performance_reviews.find_by!(employee_profile: employee_profiles(profile_key))
  end

  def complete_params(overrides = {})
    { scores: FULL_SCORES, strengths: "Sharp shoots", weaknesses: "Turnaround",
      recommendation: "retain", justification: "Strong year" }.merge(overrides)
  end

  # ── OpenCycleService ───────────────────────────────────────────

  test "opening a cycle creates one review per eligible active employee and is idempotent" do
    open_cycle!
    profiles = @cycle.performance_reviews.map(&:employee_profile_id)

    # Team employees with a manager + the manager + HR/super admins (reviewed by each other).
    expected = %i[emp_a1 emp_a2 manager_a hr_a admin_a].map { |k| employee_profiles(k).id }
    assert_equal expected.sort, profiles.sort
    # Design team has no manager -> skipped. Company B is untouched.
    assert_not_includes profiles, employee_profiles(:emp_other_team).id
    assert_not_includes profiles, employee_profiles(:emp_b).id
    assert @cycle.reload.open?
    assert @cycle.performance_reviews.all?(&:not_started?)

    assert_no_difference -> { PerformanceReview.count } do
      second = PerformanceReviews::OpenCycleService.call(cycle: @cycle, user: @hr)
      assert second.success?
      assert_equal 0, second.value
    end
  end

  test "opening a cycle skips inactive employees" do
    company_memberships(:emp_a2).update!(status: "left")
    open_cycle!
    assert_nil @cycle.performance_reviews.find_by(employee_profile: employee_profiles(:emp_a2))
  end

  test "reviewer roles: team staff by their manager, managers and HR by HR" do
    open_cycle!
    assert_equal :team_manager, review_for(:emp_a1).reviewer_role
    assert_equal :hr,           review_for(:manager_a).reviewer_role
    assert_equal :hr,           review_for(:hr_a).reviewer_role
  end

  test "opening a cycle notifies the manager with their count and never an employee" do
    employee_ids = [users(:emp_a1), users(:emp_a2), users(:emp_other_team)].map(&:id)

    assert_difference -> { Notification.where(user: @manager, event: "review_cycle_opened").count }, 1 do
      open_cycle!
    end
    assert_match "You have 2 reviews to complete by 19 Dec 2026",
                 Notification.find_by(user: @manager, event: "review_cycle_opened").body
    assert_equal 0, review_notifications(user_id: employee_ids).count
    assert_enqueued_email_with PerformanceReviewMailer, :cycle_opened,
                               args: [@manager, @cycle, 2, "/studio-a/manager/performance_reviews"]
    assert_no_employee_emails(employee_ids)
  end

  # ── SaveDraft / overall score ──────────────────────────────────

  test "overall_score is the average of the criterion scores, and drafts can be partial" do
    open_cycle!
    review = review_for(:emp_a1)

    result = PerformanceReviews::SaveDraftService.call(review: review, user: @manager,
                                                       params: { scores: { "quality" => 4, "productivity" => 3 } })
    assert result.success?, result.error
    review.reload
    assert review.draft?
    assert_equal BigDecimal("3.5"), review.overall_score
    assert_equal @manager.id, review.reviewer_id

    PerformanceReviews::SaveDraftService.call(review: review, user: @manager, params: { scores: FULL_SCORES })
    assert_equal (22.0 / 6).round(2), review.reload.overall_score.to_f
  end

  test "scores outside 1-5 are rejected" do
    open_cycle!
    result = PerformanceReviews::SaveDraftService.call(review: review_for(:emp_a1), user: @manager,
                                                       params: { scores: { "quality" => 7 } })
    assert result.failure?
  end

  # ── Submit ─────────────────────────────────────────────────────

  test "submit fails without all six scores" do
    open_cycle!
    review = review_for(:emp_a1)
    PerformanceReviews::SaveDraftService.call(review: review, user: @manager,
                                              params: complete_params(scores: FULL_SCORES.except("initiative")))
    result = PerformanceReviews::SubmitService.call(review: review, user: @manager)
    assert result.failure?
    assert_match "Initiative & learning", result.error
    assert review.reload.draft?
  end

  test "submit fails without a justification" do
    open_cycle!
    review = review_for(:emp_a1)
    PerformanceReviews::SaveDraftService.call(review: review, user: @manager, params: complete_params(justification: ""))
    result = PerformanceReviews::SubmitService.call(review: review, user: @manager)
    assert result.failure?
    assert_match "Justification", result.error
  end

  test "submit fails without training_needed when recommending training" do
    open_cycle!
    review = review_for(:emp_a1)
    PerformanceReviews::SaveDraftService.call(review: review, user: @manager, params: complete_params(recommendation: "train"))
    result = PerformanceReviews::SubmitService.call(review: review, user: @manager)
    assert result.failure?
    assert_match "Training needed", result.error

    PerformanceReviews::SaveDraftService.call(review: review, user: @manager, params: { training_needed: "Video lighting course" })
    assert PerformanceReviews::SubmitService.call(review: review, user: @manager).success?
  end

  test "a complete submit marks the review submitted and notifies HR, never the employee" do
    open_cycle!
    review = review_for(:emp_a1)
    PerformanceReviews::SaveDraftService.call(review: review, user: @manager, params: complete_params)

    assert_difference -> { Notification.where(event: "review_submitted").count }, 2 do # hr_a + admin_a
      assert PerformanceReviews::SubmitService.call(review: review, user: @manager).success?
    end
    review.reload
    assert review.submitted?
    assert review.submitted_at.present?
    assert_equal 0, review_notifications(user: users(:emp_a1)).count
    assert_no_employee_emails([users(:emp_a1).id])
  end

  # ── Sign-off / lock / reopen ───────────────────────────────────

  test "signed-off reviews can't be edited except follow_up" do
    review = performance_reviews(:a1_2025)
    assert review.signed_off?

    assert_not review.update(strengths: "changed")
    assert_includes review.errors.full_messages, "Signed-off reviews are read-only"
    review.reload

    assert_not review.scores.first.update(score: 1)
    assert review.update(follow_up: "Turnaround improved from 5 to 3 days")
    assert_equal "Turnaround improved from 5 to 3 days", review.reload.follow_up
  end

  test "save draft refuses a signed-off review" do
    result = PerformanceReviews::SaveDraftService.call(review: performance_reviews(:a1_2025), user: @manager,
                                                       params: { strengths: "hack" })
    assert result.failure?
  end

  test "only HR can sign off, never their own review, and reopen sends it back with a note" do
    open_cycle!
    review = review_for(:emp_a1)
    PerformanceReviews::SaveDraftService.call(review: review, user: @manager, params: complete_params)
    PerformanceReviews::SubmitService.call(review: review, user: @manager)

    assert PerformanceReviews::SignOffService.call(review: review, user: @manager).failure?

    reopened = PerformanceReviews::ReopenService.call(review: review, user: @hr, note: "Add detail on client work")
    assert reopened.success?, reopened.error
    assert review.reload.draft?
    assert_equal 1, Notification.where(user: @manager, event: "review_reopened").count

    PerformanceReviews::SubmitService.call(review: review, user: @manager)
    assert PerformanceReviews::SignOffService.call(review: review.reload, user: @hr).success?
    assert review.reload.signed_off?
    assert_equal @hr.id, review.signed_off_by

    own = review_for(:hr_a)
    assert PerformanceReviews::SignOffService.call(review: own, user: @hr).failure?
  end

  test "close keeps incomplete reviews as they are" do
    open_cycle!
    assert PerformanceReviews::CloseCycleService.call(cycle: @cycle, user: @hr).success?
    assert @cycle.reload.closed?
    assert review_for(:emp_a2).not_started?
  end

  test "remind notifies the expected reviewer only" do
    open_cycle!
    assert_difference -> { Notification.where(user: @manager, event: "review_reminder").count }, 1 do
      assert PerformanceReviews::RemindService.call(review: review_for(:emp_a1), user: @hr).success?
    end
    # Manager's own review is written by HR: reminder goes to the other HR user, not the manager.
    PerformanceReviews::RemindService.call(review: review_for(:manager_a), user: @hr)
    assert_equal 1, Notification.where(user: users(:admin_a), event: "review_reminder").count
    assert_equal 1, Notification.where(user: @manager, event: "review_reminder").count
  end

  test "no service ever notifies or emails an employee-role user" do
    employee_ids = CompanyMembership.where(role: "employee").pluck(:user_id)
    open_cycle!
    [:emp_a1, :emp_a2].each do |k|
      review = review_for(k)
      PerformanceReviews::RemindService.call(review: review, user: @hr)
      PerformanceReviews::SaveDraftService.call(review: review, user: @manager, params: complete_params)
      PerformanceReviews::SubmitService.call(review: review, user: @manager)
    end
    PerformanceReviews::ReopenService.call(review: review_for(:emp_a1), user: @hr, note: "More detail")
    PerformanceReviews::SubmitService.call(review: review_for(:emp_a1), user: @manager)
    PerformanceReviews::SignOffService.call(review: review_for(:emp_a1), user: @hr)
    PerformanceReviews::CloseCycleService.call(cycle: @cycle, user: @hr)

    assert_equal 0, review_notifications(user_id: employee_ids).count
    assert_no_employee_emails(employee_ids)
  end

  private

  # Employees DO get their own self-assessment notifications (open, reminder,
  # sent back). Nothing else from the review feature may reach them.
  def review_notifications(**where)
    Notification.where(**where).where.not(event: SelfAssessments::Notifier::EMPLOYEE_EVENTS)
  end

  def assert_no_employee_emails(user_ids)
    emails = User.where(id: user_ids).pluck(:email)
    perform_enqueued_jobs
    review_mail = ActionMailer::Base.deliveries.reject { |m| m.subject.to_s.include?("self-assessment") }
    recipients  = review_mail.flat_map(&:to)
    assert (recipients & emails).empty?, "Employee received a review email: #{recipients & emails}"
    employee_mail = ActionMailer::Base.deliveries.select { |m| (m.to & emails).any? }
    employee_mail.each do |m|
      assert_no_match(/performance|review/i, m.subject.to_s + m.body.encoded, "Employee email mentions the review")
    end
  end
end
