require "test_helper"

class SelfAssessments::ServicesTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper
  include ActiveJob::TestHelper
  include SelfAssessmentTestHelper

  setup do
    @company = companies(:studio_a)
    @cycle   = review_cycles(:a_2026)
  end

  def active_profiles(company = @company)
    EmployeeProfile.kept.joins(:company_membership)
                   .where(company_memberships: { company_id: company.id, status: "active", deleted_at: nil })
  end

  # ── OpenService ────────────────────────────────────────────────

  test "opening a cycle creates one self-assessment per active employee, and again creates nothing" do
    open_cycle!
    assert_equal active_profiles.count, @cycle.self_assessments.count
    assert_equal active_profiles.pluck(:id).sort, @cycle.self_assessments.pluck(:employee_profile_id).sort
    assert @cycle.self_assessments.all?(&:not_started?)

    assert_no_difference -> { SelfAssessment.count } do
      assert_no_difference -> { Notification.where(event: "self_assessment_opened").count } do
        SelfAssessments::OpenService.call(cycle: @cycle)
        PerformanceReviews::OpenCycleService.call(cycle: @cycle, user: users(:hr_a))
      end
    end
  end

  test "suspended staff don't get one and other companies are untouched" do
    company_memberships(:emp_a2).update!(status: "suspended")
    open_cycle!
    assert_nil @cycle.self_assessments.find_by(employee_profile: employee_profiles(:emp_a2))
    assert_equal 0, SelfAssessment.where(company: companies(:studio_b)).count
  end

  test "employees are told it's open, with the self-assessment date and no mention of the review" do
    open_cycle!
    note = Notification.find_by!(user: users(:emp_a1), event: "self_assessment_opened")
    assert_equal "Your 2026 Year-end self-assessment is open. Please complete it by 12 Dec 2026.", note.body
    assert_no_match(/review|manager|performance/i, note.title + note.body)
    assert_enqueued_email_with SelfAssessmentMailer, :opened, args: [users(:emp_a1), self_assessment_for(:emp_a1)]
  end

  # ── SaveDraftService ───────────────────────────────────────────

  test "only the employee can save their own draft, and only while it's editable" do
    open_cycle!
    sa = self_assessment_for(:emp_a1)
    assert SelfAssessments::SaveDraftService.call(self_assessment: sa, user: users(:emp_a2), params: { goals: "x" }).failure?
    assert SelfAssessments::SaveDraftService.call(self_assessment: sa, user: users(:manager_a), params: { goals: "x" }).failure?
    assert_nil sa.reload.goals
  end

  test "a draft never creates company feedback, even if company answers are sent along" do
    open_cycle!
    sa = self_assessment_for(:emp_a1)
    assert_no_difference -> { CompanyFeedbackResponse.count } do
      save_draft!(sa, REQUIRED_ANSWERS.merge(COMPANY_FEEDBACK).merge("scores" => SCORES))
    end
    refute sa.company_feedback_submitted?
  end

  # ── SubmitService ──────────────────────────────────────────────

  test "submit writes the personal answers and one anonymous feedback row, together" do
    open_cycle!
    sa = self_assessment_for(:emp_a1)
    assert_difference -> { CompanyFeedbackResponse.count }, 1 do
      complete!(sa, company_feedback: COMPANY_FEEDBACK)
    end
    assert sa.submitted?
    assert sa.company_feedback_submitted?
    assert_equal BigDecimal("4.0"), sa.overall_self_score

    row = CompanyFeedbackResponse.last
    assert_equal 9, row.recommend_score
    assert_equal teams(:production).id, row.team_id
    assert_equal @cycle.id, row.review_cycle_id
  end

  test "section 4 is optional" do
    open_cycle!
    sa = self_assessment_for(:emp_a1)
    assert_no_difference -> { CompanyFeedbackResponse.count } do
      complete!(sa, company_feedback: { "recommend_score" => "", "likes_most" => "  " })
    end
    assert sa.submitted?
    refute sa.company_feedback_submitted?
  end

  test "if the feedback write fails, the personal submit rolls back" do
    open_cycle!
    sa = self_assessment_for(:emp_a1)
    save_draft!(sa, REQUIRED_ANSWERS.merge("scores" => SCORES))

    CompanyFeedbackResponse.class_eval { alias_method :__orig_save!, :save!; define_method(:save!) { |*| raise ActiveRecord::StatementInvalid, "boom" } }
    begin
      result = SelfAssessments::SubmitService.call(self_assessment: sa, user: users(:emp_a1), company_feedback: COMPANY_FEEDBACK)
    ensure
      CompanyFeedbackResponse.class_eval { alias_method :save!, :__orig_save!; remove_method :__orig_save! }
    end
    assert result.failure?
    sa.reload
    refute sa.submitted?
    refute sa.company_feedback_submitted?
    assert_equal 0, CompanyFeedbackResponse.count
  end

  test "if the personal submit fails, no feedback row is left behind" do
    open_cycle!
    sa = self_assessment_for(:emp_a1)
    save_draft!(sa, REQUIRED_ANSWERS.merge("scores" => SCORES))
    sa.define_singleton_method(:save!) { |*| raise ActiveRecord::StatementInvalid, "boom" }

    result = SelfAssessments::SubmitService.call(self_assessment: sa, user: users(:emp_a1), company_feedback: COMPANY_FEEDBACK)
    assert result.failure?
    assert_equal 0, CompanyFeedbackResponse.count
    refute SelfAssessment.find(sa.id).submitted?
  end

  test "invalid company answers stop the submit without saving anything" do
    open_cycle!
    sa = self_assessment_for(:emp_a1)
    save_draft!(sa, REQUIRED_ANSWERS.merge("scores" => SCORES))
    result = SelfAssessments::SubmitService.call(self_assessment: sa, user: users(:emp_a1),
                                                 company_feedback: { "recommend_score" => "11" })
    assert result.failure?
    refute sa.reload.submitted?
    assert_equal 0, CompanyFeedbackResponse.count
  end

  test "submitting notifies the team manager and nobody else" do
    open_cycle!
    sa = self_assessment_for(:emp_a1)
    before = Notification.pluck(:id)
    complete!(sa)
    created = Notification.where.not(id: before)
    assert_equal [users(:manager_a).id], created.pluck(:user_id)
    assert_equal "James Miller has submitted their self-assessment", created.first.title
  end

  test "a manager submitting their own self-assessment notifies nobody" do
    open_cycle!
    sa = self_assessment_for(:manager_a)
    before = Notification.count
    complete!(sa)
    assert_equal before, Notification.count
  end

  # ── ReopenService ──────────────────────────────────────────────

  test "HR reopens with a note; resubmitting never sends company feedback twice" do
    open_cycle!
    sa = self_assessment_for(:emp_a1)
    complete!(sa, company_feedback: COMPANY_FEEDBACK)

    assert SelfAssessments::ReopenService.call(self_assessment: sa, user: users(:manager_a), note: "x").failure?
    assert SelfAssessments::ReopenService.call(self_assessment: sa, user: users(:hr_a), note: "").failure?

    result = SelfAssessments::ReopenService.call(self_assessment: sa, user: users(:hr_a), note: "Please add your goals in more detail")
    assert result.success?, result.error
    sa.reload
    assert sa.draft?
    assert sa.company_feedback_submitted?, "the flag stays so it can't be sent again"
    assert_equal 1, CompanyFeedbackResponse.count
    assert_equal "Please add your goals in more detail", sa.reopen_note

    assert_no_difference -> { CompanyFeedbackResponse.count } do
      complete!(sa, company_feedback: COMPANY_FEEDBACK.merge("recommend_score" => "2"))
    end
    assert_equal 9, CompanyFeedbackResponse.last.recommend_score
  end

  test "submitted self-assessments can't be edited by the employee until HR reopens them" do
    open_cycle!
    sa = self_assessment_for(:emp_a1)
    complete!(sa)
    result = SelfAssessments::SaveDraftService.call(self_assessment: sa, user: users(:emp_a1), params: { goals: "changed" })
    assert result.failure?
    assert_equal "Learn video editing; lead a shoot", sa.reload.goals

    SelfAssessments::ReopenService.call(self_assessment: sa, user: users(:hr_a), note: "More detail")
    save_draft!(sa.reload, "goals" => "changed")
    assert_equal "changed", sa.goals
  end

  # ── ReminderService ────────────────────────────────────────────

  test "reminds people who haven't submitted, 3 days before and on the due date, once a day" do
    open_cycle!
    complete!(self_assessment_for(:emp_a2))
    due = @cycle.self_assessment_due_on

    travel_to(due - 4) { assert_equal 0, SelfAssessments::ReminderService.call(today: due - 4).value }
    travel_to(due - 3) do
      sent = SelfAssessments::ReminderService.call(today: due - 3).value
      assert_equal @cycle.self_assessments.pending.count, sent
      assert_equal 0, SelfAssessments::ReminderService.call(today: due - 3).value, "nothing new the same day"
    end
    assert_equal 0, Notification.where(user: users(:emp_a2), event: "self_assessment_reminder").count
    travel_to(due) { assert_equal @cycle.self_assessments.pending.count, SelfAssessments::ReminderService.call(today: due).value }
    note = Notification.find_by!(user: users(:emp_a1), event: "self_assessment_reminder")
    assert_no_match(/review|manager|performance/i, note.title + note.body)
  end

  # ── The only employee notifications ────────────────────────────

  test "employees only ever get their own self-assessment notifications, none mentioning the review" do
    employee_ids = CompanyMembership.where(role: "employee").pluck(:user_id)
    open_cycle!
    sa = self_assessment_for(:emp_a1)
    complete!(sa, company_feedback: COMPANY_FEEDBACK)
    SelfAssessments::ReopenService.call(self_assessment: sa, user: users(:hr_a), note: "More detail")
    SelfAssessments::ReminderService.call(today: @cycle.self_assessment_due_on)
    review = @cycle.performance_reviews.find_by!(employee_profile: employee_profiles(:emp_a1))
    PerformanceReviews::SaveDraftService.call(review: review, user: users(:manager_a),
      params: { scores: PerformanceReview::CRITERION_KEYS.index_with { 3 }, strengths: "s", weaknesses: "w",
                recommendation: "retain", justification: "j" })
    PerformanceReviews::SubmitService.call(review: review, user: users(:manager_a))

    notes = Notification.where(user_id: employee_ids)
    assert notes.any?
    assert_equal [], notes.pluck(:event).uniq - SelfAssessments::Notifier::EMPLOYEE_EVENTS
    notes.each { |n| assert_no_match(/review|performance|manager/i, "#{n.title} #{n.body} #{n.link}") }

    emails = User.where(id: employee_ids).pluck(:email)
    perform_enqueued_jobs
    ActionMailer::Base.deliveries.select { |m| (m.to & emails).any? }.each do |m|
      assert_match(/self-assessment/i, m.subject)
      assert_no_match(/performance|review/i, m.subject + m.body.encoded)
    end
  end
end
