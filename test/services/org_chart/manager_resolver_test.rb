require "test_helper"

class OrgChart::ManagerResolverTest < ActiveSupport::TestCase
  include OrgChartTestHelper

  test "with nothing set up by HR" do
    company_wide = add_person("Kemi Ade")
    assert_equal cm(:manager_a).id, manager_id_of(cm(:emp_a1))
    assert_equal :team, line_for(cm(:emp_a1)).source
    [cm(:manager_a), cm(:hr_a), cm(:emp_other_team), company_wide].each do |m|
      assert_equal cm(:admin_a).id, manager_id_of(m), m.display_name
      assert_equal :owner, line_for(m).source
    end
    assert_nil manager_id_of(cm(:admin_a))
    assert_equal :top, line_for(cm(:admin_a)).source
  end

  test "the team manager comes before reports_to" do
    cm(:emp_a1).update_columns(reports_to_id: cm(:hr_a).id)
    assert_equal cm(:manager_a).id, manager_id_of(cm(:emp_a1))
  end

  test "reports_to comes before the owner" do
    cm(:emp_other_team).update!(reports_to: cm(:hr_a))
    assert_equal [cm(:hr_a).id, :hr], line_for(cm(:emp_other_team)).to_a.first(2)
  end

  test "the owner ignores a reports_to" do
    cm(:admin_a).update_columns(reports_to_id: cm(:hr_a).id)
    assert_nil manager_id_of(cm(:admin_a))
  end

  test "a manager who is suspended, leaves or is demoted: people fall back to reports_to, then the owner" do
    cm(:emp_a2).update_columns(reports_to_id: cm(:hr_a).id)
    [{ status: "suspended" }, { status: "left" }, { role: "employee" }, { deleted_at: Time.current }].each do |change|
      before = cm(:manager_a).reload.slice(*change.keys)
      cm(:manager_a).update_columns(change)
      assert_equal cm(:admin_a).id, manager_id_of(cm(:emp_a1)), change.to_s
      assert_equal cm(:hr_a).id,    manager_id_of(cm(:emp_a2)), change.to_s
      cm(:manager_a).update_columns(before)
    end
  end

  test "an inactive or deleted team's manager is ignored" do
    teams(:production).update_columns(active: false)
    assert_equal cm(:admin_a).id, manager_id_of(cm(:emp_a1))
    teams(:production).update_columns(active: true, deleted_at: Time.current)
    assert_equal cm(:admin_a).id, manager_id_of(cm(:emp_a1))
  end

  test "an inactive reports_to is ignored and flagged" do
    cm(:emp_other_team).update!(reports_to: cm(:hr_a))
    cm(:hr_a).update!(status: "left")
    line = line_for(cm(:emp_other_team))
    assert_equal [cm(:admin_a).id, :inactive], [line.manager_id, line.ignored]
  end

  test "no active super admin: rule 4 gives no manager" do
    cm(:admin_a).update_columns(status: "left")
    assert_equal [nil, :none], line_for(cm(:hr_a)).to_a.first(2)
    assert_equal cm(:manager_a).id, manager_id_of(cm(:emp_a1))
  end

  test "two managers of one team: the oldest" do
    older = add_person("Older Manager", role: "team_manager", manages: teams(:production))
    older.update_columns(created_at: 2.years.ago)
    assert_equal older.id, manager_id_of(cm(:emp_a1))
  end

  test "managers and HR who work in a managed team still report to the owner" do
    employee_profiles(:hr_a).update_columns(team_id: teams(:production).id)
    assert_equal cm(:admin_a).id, manager_id_of(cm(:hr_a))
    assert_equal cm(:admin_a).id, manager_id_of(cm(:manager_a)) # fixture: works in Production
  end

  test "moving team changes the line by itself" do
    design_manager = add_person("Maya Stone", role: "team_manager", manages: teams(:design))
    employee_profiles(:emp_a1).update!(team: teams(:design))
    assert_equal design_manager.id, manager_id_of(cm(:emp_a1))
  end

  test "owner: the oldest super admin, the chosen one, then the default again if they leave" do
    second = add_person("Second Admin", role: "super_admin")
    created(:admin_a, 3.years.ago)
    company = companies(:studio_a)
    assert_equal cm(:admin_a), OrgChart::Owner.for(company)
    assert_equal cm(:admin_a).id, manager_id_of(second)

    company.update!(owner_membership: second)
    assert_equal second, OrgChart::Owner.for(company)
    assert_equal second.id, manager_id_of(cm(:admin_a))

    second.update!(status: "left")
    assert_equal cm(:admin_a), OrgChart::Owner.for(company.reload)
  end

  test "the owner must be an active super admin of the same company" do
    company = companies(:studio_a)
    [cm(:hr_a), cm(:admin_b), add_person("Gone", role: "super_admin", status: "suspended")].each do |m|
      assert_not company.update(owner_membership_id: m.id), m.display_name
      company.reload
    end
  end

  test "matches the manager leave requests and probations go to" do
    older = add_person("Older Manager", role: "team_manager", manages: teams(:production))
    older.update_columns(created_at: 2.years.ago)
    profile = employee_profiles(:emp_a1)
    type = LeaveType.create!(company: companies(:studio_a), name: "Unpaid org", category: "other", requires_balance: false, default_days: 0)
    result = Leave::RequestService.call(profile: profile, leave_type: type, params: { start_date: Date.current + 30, end_date: Date.current + 31 })
    assert result.success?, result.error

    notified = Notification.where(event: "leave_requested").pluck(:user_id)
    assert_equal [older.user_id], notified
    assert_equal older.id, manager_id_of(cm(:emp_a1))
    assert_equal older, Probations::Notifier.team_manager_for(profile)
  end
end
