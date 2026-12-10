require "test_helper"

class ProbationPoliciesTest < ActiveSupport::TestCase
  include ProbationTestHelper

  setup do
    travel_to Date.new(2026, 12, 10)
    @james   = start_probation!(:emp_a1, starts_on: "2026-09-14")
    @michael = start_probation!(:emp_other_team, starts_on: "2026-09-14")
    @hr_own  = start_probation!(:hr_a, starts_on: "2026-09-14", user: users(:admin_a))
    @b       = start_probation!(:emp_b, starts_on: "2026-09-14", user: users(:hr_b))
  end

  teardown { travel_back }

  test "HR sees every probation in their company except their own" do
    visible = ProbationPolicy.visible_to(company_memberships(:hr_a))
    assert_equal [@james, @michael].map(&:id).sort, visible.pluck(:id).sort
    assert_includes ProbationPolicy.visible_to(company_memberships(:admin_a)).pluck(:id), @hr_own.id
  end

  test "managers and employees see no probation records" do
    assert_empty ProbationPolicy.visible_to(company_memberships(:manager_a))
    assert_empty ProbationPolicy.visible_to(company_memberships(:emp_a1))
    assert_empty ProbationPolicy.visible_to(nil)
  end

  test "a manager sees reviews for employee-role staff in their own team only" do
    visible = ProbationReviewPolicy.visible_to(company_memberships(:manager_a))
    assert_equal [@james.id], visible.distinct.pluck(:probation_id)
    assert_empty ProbationReviewPolicy.visible_to(company_memberships(:emp_a1))
  end

  test "the reviewer can edit an open review; HR acts only on others' reviews" do
    review = @james.reviews.last
    assert ProbationReviewPolicy.new(users(:manager_a), review).edit?
    assert_not ProbationReviewPolicy.new(users(:hr_a), review).edit?, "Tunde writes James's review"
    assert ProbationReviewPolicy.new(users(:hr_a), review).remind?
    assert_not ProbationReviewPolicy.new(users(:manager_a), review).remind?
    assert_not ProbationReviewPolicy.new(users(:emp_a1), review).show?

    own = @hr_own.reviews.last
    assert_not ProbationReviewPolicy.new(users(:hr_a), own).show?
    assert ProbationReviewPolicy.new(users(:admin_a), own).edit?
  end

  test "extending is offered only while months are left under the cap" do
    policy = -> { ProbationPolicy.new(users(:hr_a), @james.reload) }
    assert policy.call.extend_probation?
    Probations::ExtendService.call(probation: @james, user: users(:hr_a), months: 3, reason: "x")
    assert_not policy.call.extend_probation?
    assert policy.call.decide?
  end
end
