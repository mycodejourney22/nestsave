require "test_helper"

class SelfAssessmentTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper
  include SelfAssessmentTestHelper

  setup do
    @cycle = open_cycle!
    @sa    = self_assessment_for(:emp_a1)
  end

  test "submit needs every self-score and the required answers" do
    save_draft!(@sa, "proudest_work" => "x")
    refute @sa.valid?(:submit)
    message = @sa.errors.full_messages.to_sentence
    assert_match "Self-score: Quality of work", message
    assert_match "What was your biggest challenge", message
    assert_match "How well does your manager support you?", message

    result = SelfAssessments::SubmitService.call(self_assessment: @sa, user: users(:emp_a1))
    assert result.failure?
    refute @sa.reload.submitted?
  end

  test "a draft can be partial" do
    save_draft!(@sa, "standout_moment" => "Wedding season", "scores" => { "quality" => { "score" => "3" } })
    assert @sa.draft?
    assert_equal 3, @sa.score_for(:quality)
  end

  test "overall_self_score is the average of the self-scores" do
    save_draft!(@sa, "scores" => { "quality" => { "score" => "5" }, "productivity" => { "score" => "4" },
                                   "teamwork" => { "score" => "4" } })
    assert_equal BigDecimal("4.33"), @sa.overall_self_score
    save_draft!(@sa, "scores" => { "quality" => { "score" => "" } })
    assert_equal BigDecimal("4.0"), @sa.overall_self_score
  end

  test "previous goals outcome is required only when there are last year's goals to look back on" do
    complete!(@sa) # no earlier self-assessment: not needed even though a 2025 cycle exists

    # Next year, the 2026 goals have to be reviewed.
    @cycle.update!(status: "closed")
    next_cycle = ReviewCycle.create!(company: companies(:studio_a), name: "2027 Year-end", status: "draft",
                                     period_start: Date.new(2027, 1, 1), period_end: Date.new(2027, 12, 31),
                                     manager_due_on: Date.new(2027, 12, 19))
    open_cycle!(next_cycle)
    sa27 = self_assessment_for(:emp_a1, next_cycle)
    assert_equal "Learn video editing; lead a shoot", sa27.previous_goals

    save_draft!(sa27, REQUIRED_ANSWERS.merge("scores" => SCORES))
    refute sa27.valid?(:submit)
    assert_match "Did you achieve last year's goals?", sa27.errors.full_messages.to_sentence

    save_draft!(sa27, "previous_goals_outcome" => "partly")
    assert sa27.valid?(:submit)
  end

  test "the shout-out must be a colleague in the same company, not yourself" do
    @sa.shout_out_employee_profile_id = employee_profiles(:emp_a1).id
    refute @sa.valid?
    @sa.shout_out_employee_profile_id = employee_profiles(:emp_b).id
    refute @sa.valid?
    @sa.shout_out_employee_profile_id = employee_profiles(:emp_a2).id
    assert @sa.valid?
  end

  test "self-scores reuse the review criteria" do
    score = @sa.scores.build(criterion: "made_up", score: 3)
    refute score.valid?
  end

  test "a submitted self-assessment is read-only" do
    complete!(@sa)
    @sa.goals = "changed"
    refute @sa.save
    refute @sa.scores.first.update(score: 1)
  end

  test "the self-assessment deadline must come before the managers' deadline" do
    cycle = ReviewCycle.new(company: companies(:studio_a), name: "X", period_start: Date.new(2027, 1, 1),
                            period_end: Date.new(2027, 12, 31), manager_due_on: Date.new(2027, 12, 10),
                            self_assessment_due_on: Date.new(2027, 12, 10))
    refute cycle.valid?
    assert_includes cycle.errors[:self_assessment_due_on], "must be before the managers' deadline"

    cycle.self_assessment_due_on = nil
    assert cycle.valid?, "defaults to a week before"
    assert_equal Date.new(2027, 12, 3), cycle.self_assessment_due_on
  end
end
