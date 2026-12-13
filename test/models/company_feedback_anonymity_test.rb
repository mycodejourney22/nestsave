require "test_helper"

# Anonymity is the hard rule for company feedback.
class CompanyFeedbackAnonymityTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper
  include SelfAssessmentTestHelper

  setup do
    @cycle = open_cycle!
  end

  def results(**opts)
    SelfAssessments::CompanyFeedbackResults.new(cycle: @cycle, **opts)
  end

  test "the table has no column that could identify a person, and no timestamps" do
    columns = CompanyFeedbackResponse.column_names
    identifying = columns.grep(/user|membership|employee|profile|self_assessment|_by\z|ip|email|name/)
    assert_empty identifying
    assert_empty columns.grep(/_at\z|_on\z/), "no submission time that could be matched to submitted_at"
    assert_equal %w[company_id feels_informed has_tools id likes_least likes_most management_suggestions
                    recommend_reason recommend_score review_cycle_id sees_self_here_next_year team_id tools_missing].sort,
                 columns.sort
  end

  test "there is no way from a self-assessment to its feedback row or back" do
    sa = self_assessment_for(:emp_a1)
    complete!(sa, company_feedback: COMPANY_FEEDBACK)
    row = CompanyFeedbackResponse.last

    sa_links  = SelfAssessment.reflect_on_all_associations.map(&:klass)
    row_links = CompanyFeedbackResponse.reflect_on_all_associations.map(&:klass)
    refute_includes sa_links, CompanyFeedbackResponse
    assert_empty row_links & [SelfAssessment, User, CompanyMembership, EmployeeProfile]
    assert_equal ["company_feedback_submitted"], SelfAssessment.column_names.grep(/company_feedback|response/)
    assert_nil row.attributes.values.find { |v| [sa.id, sa.employee_profile_id, users(:emp_a1).id].include?(v) }
  end

  test "under 5 responses company-wide, nothing is shown" do
    company = companies(:studio_a)
    4.times { |i| CompanyFeedbackResponse.create!(review_cycle: @cycle, company: company, recommend_score: 9, likes_most: "C#{i}") }
    r = results
    refute r.enough_overall?
    refute r.visible?
    assert_nil r.enps
    assert_empty r.csv_rows

    CompanyFeedbackResponse.create!(review_cycle: @cycle, company: company, recommend_score: 9)
    assert results.visible?
    assert_equal 5, results.csv_rows.size
  end

  test "a team under 5 is never shown, and small groups can't be worked out by subtraction" do
    add_employees!(3, team: teams(:production))   # Production: 3 fixtures + 3 = 6 people
    add_employees!(1, team: teams(:design))       # Design: 2 people
    @cycle.update_column(:status, "draft")
    open_cycle!
    submit_feedback_for_team!(@cycle, teams(:production))
    submit_feedback_for_team!(@cycle, teams(:design))

    r = results
    assert r.enough_overall?
    assert_empty r.selectable_team_ids, "Design (2) would be total minus Production"
    refute results(team_id: teams(:design).id).visible?
    refute results(team_id: teams(:production).id).visible?

    # With 5+ in Design as well, both can be shown on their own.
    add_employees!(3, team: teams(:design))
    SelfAssessments::OpenService.call(cycle: @cycle)
    submit_feedback_for_team!(@cycle, teams(:design))
    r = results
    assert_includes r.selectable_team_ids, teams(:design).id
    assert results(team_id: teams(:design).id).visible?
    assert_equal 5, results(team_id: teams(:design).id).count
  end

  test "eNPS from real submissions: promoters 9-10, detractors 0-6, passives 7-8 ignored" do
    add_employees!(8, team: nil) # + HR and the super admin, who have no team
    SelfAssessments::OpenService.call(cycle: @cycle)
    # 10 people with no team: 4 promoters, 4 passives, 2 detractors => 40% - 20% = +20
    submit_feedback_for_team!(@cycle, nil, scores: [10, 9, 9, 10, 8, 7, 8, 7, 6, 0])
    assert_equal 10, CompanyFeedbackResponse.where(review_cycle: @cycle).count
    assert_equal 20, results.enps
    assert_equal({ 0 => 1, 1 => 0, 2 => 0, 3 => 0, 4 => 0, 5 => 0, 6 => 1, 7 => 2, 8 => 2, 9 => 2, 10 => 2 },
                 results.distribution)
  end

  test "eNPS maths on a known set" do
    company = companies(:studio_a)
    [10, 9, 9, 9, 8, 7, 6, 5, 0, 10].each do |s|
      CompanyFeedbackResponse.create!(review_cycle: @cycle, company: company, recommend_score: s)
    end
    # promoters 5 (50%), detractors 3 (30%) => +20
    assert_equal 20, results.enps
  end

  test "comments come back in random order, not submission order" do
    company = companies(:studio_a)
    texts = (1..8).map { |i| "Comment #{i}" }
    texts.each { |t| CompanyFeedbackResponse.create!(review_cycle: @cycle, company: company, likes_most: t) }
    orders = Array.new(10) { results.comments["likes_most"] }
    assert orders.all? { |o| o.sort == texts.sort }
    refute orders.all? { |o| o == texts }, "comments must not come back in submission order"
  end
end
