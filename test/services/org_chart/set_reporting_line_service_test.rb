require "test_helper"

class OrgChart::SetReportingLineServiceTest < ActiveSupport::TestCase
  include OrgChartTestHelper

  test "sets and clears a line" do
    assert set_line(cm(:emp_other_team), cm(:hr_a)).success?
    assert_equal cm(:hr_a).id, manager_id_of(cm(:emp_other_team))
    assert set_line(cm(:emp_other_team), nil).success?
    assert_equal cm(:admin_a).id, manager_id_of(cm(:emp_other_team))
  end

  test "refuses someone covered by their team" do
    result = set_line(cm(:emp_a1), cm(:hr_a))
    assert result.failure?
    assert_equal "James Miller reports to Tunde Manager through the Production team. Change the team to change this.", result.error
    assert_nil cm(:emp_a1).reload.reports_to_id
  end

  test "refuses the owner, themselves, inactive people and other companies" do
    assert_match "is the owner", set_line(cm(:admin_a), cm(:hr_a)).error
    assert_match "themselves", set_line(cm(:hr_a), cm(:hr_a)).error
    gone = add_person("Gone Person", status: "left")
    [gone, cm(:hr_b), cm(:admin_b)].each do |target|
      assert_match "active in this company", set_line(cm(:hr_a), target).error
    end
    assert_nil cm(:hr_a).reload.reports_to_id
  end

  test "refuses a direct loop, a longer loop and a loop through a team" do
    third = add_person("Third Person")
    assert set_line(cm(:hr_a), cm(:emp_other_team)).success?
    assert_match "already reports to them", set_line(cm(:emp_other_team), cm(:hr_a)).error

    assert set_line(cm(:emp_other_team), third).success?
    assert_match "already reports to them", set_line(third, cm(:hr_a)).error

    assert_match "already reports to them", set_line(cm(:manager_a), cm(:emp_a1)).error
  end

  test "the model refuses a loop on its own too" do
    m = cm(:manager_a)
    assert_not m.update(reports_to: cm(:emp_a1))
  end

  test "someone can still be suspended when people report to them" do
    set_line(cm(:emp_other_team), cm(:hr_a))
    assert cm(:hr_a).update(status: "suspended")
    assert cm(:emp_other_team).reload.update(status: "suspended")
  end

  test "setting and clearing changes nothing but reports_to" do
    watched = -> {
      [CompanyMembership, LeaveRequest, PerformanceReview, Probation, EmployeeProfile].map do |k|
        k.order(:id).map { |r| r.attributes.except("reports_to_id", "updated_at") }
      end
    }
    before = watched.call
    assert set_line(cm(:emp_other_team), cm(:hr_a)).success?
    assert_equal before, watched.call
    assert set_line(cm(:emp_other_team), nil).success?
    assert_equal before, watched.call
  end

  test "a new owner loses any reporting line they had" do
    second = add_person("Second Admin", role: "super_admin")
    created(:admin_a, 3.years.ago)
    assert set_line(second, cm(:hr_a)).success?
    assert OrgChart::SetOwnerService.call(company: companies(:studio_a), membership_id: second.id).success?
    assert_nil second.reload.reports_to_id
  end
end
