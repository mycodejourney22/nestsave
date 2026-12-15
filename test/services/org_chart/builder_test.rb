require "test_helper"

class OrgChart::BuilderTest < ActiveSupport::TestCase
  include OrgChartTestHelper

  def chart = OrgChart::Builder.call(companies(:studio_a).reload)

  test "one column per team manager, then everyone else, and everyone appears once" do
    c = chart
    assert_equal "Sam Super", c.owner.name
    assert_equal ["Production"], c.team_columns.map(&:team)
    assert_equal ["James Miller", "Lucy Park"], c.team_columns.first.rows.map { |p, _| p.name }
    assert_equal ["Hana HR", "Michael Obi"], c.no_team_manager.rows.map { |p, _| p.name }
    shown = [c.owner, *c.team_columns.map(&:manager), *c.columns.flat_map { |col| col.rows.map(&:first) }]
    assert_equal c.size, shown.uniq.size
    assert_equal c.size, shown.size
  end

  test "pending, suspended, left and deleted people are left out" do
    %w[pending suspended left].each { |s| add_person("Hidden #{s}", status: s) }
    add_person("Hidden deleted", deleted_at: Time.current)
    assert_equal 6, chart.size
  end

  test "an exception moves someone, and their reports, under their new manager" do
    assert set_line(cm(:emp_other_team), cm(:manager_a)).success?
    under = add_person("Deep Person")
    assert set_line(under, cm(:emp_other_team)).success?

    c = chart
    assert_includes c.team_columns.first.rows.map { |p, d| [p.name, d] }, ["Michael Obi", 0]
    assert_includes c.team_columns.first.rows.map { |p, d| [p.name, d] }, ["Deep Person", 1]
    assert_equal ["Hana HR"], c.no_team_manager.rows.map { |p, _| p.name }
    assert_equal ["Michael Obi", "Tunde Manager", "Sam Super"], c.person(under.id).managers_above.map(&:name)
  end

  test "a second manager of a team is listed under no team manager" do
    add_person("Newer Manager", role: "team_manager", manages: teams(:production)).update_columns(created_at: 1.year.from_now)
    c = chart
    assert_equal 1, c.team_columns.size
    assert_includes c.no_team_manager.rows.map { |p, _| p.name }, "Newer Manager"
  end

  test "preferred name is used, and someone without a profile shows by name only" do
    employee_profiles(:emp_a2).update!(preferred_name: "Lu")
    employee_profiles(:hr_a).destroy!
    c = chart
    assert_equal "Lu", c.person(cm(:emp_a2).id).name
    hr = c.person(cm(:hr_a).id)
    assert_equal ["Hana HR", nil, nil], [hr.name, hr.job_title, hr.team]
  end

  test "works with no owner" do
    cm(:admin_a).update_columns(status: "left")
    c = chart
    assert_nil c.owner
    assert_equal 5, c.size
    assert_equal ["Production"], c.team_columns.map(&:team)
  end

  test "a loop made later by a team move is broken and flagged" do
    # Tunde reports to Michael, who then joins Tunde's team.
    assert set_line(cm(:manager_a), cm(:emp_other_team)).success?
    employee_profiles(:emp_other_team).update!(team: teams(:production))

    c = Timeout.timeout(5) { chart }
    assert_equal 6, c.size
    assert_equal "Sam Super", c.person(cm(:manager_a).id).manager.name
    assert_equal "Tunde Manager", c.person(cm(:emp_other_team).id).manager.name

    review = OrgChart::Review.new(companies(:studio_a))
    assert_equal [["Tunde Manager", :loop]], review.ignored_lines.map { |e| [e.name, e.line.ignored] }
  end

  test "a loop with no owner is still broken" do
    cm(:hr_a).update_columns(reports_to_id: cm(:emp_other_team).id)
    cm(:emp_other_team).update_columns(reports_to_id: cm(:hr_a).id)
    cm(:admin_a).update_columns(status: "left")
    c = Timeout.timeout(5) { chart }
    assert_nil c.person(cm(:hr_a).id).manager
    assert_equal 5, c.no_team_manager.size + c.team_columns.sum { |col| col.size + 1 }
  end

  test "the number of queries doesn't grow with the number of people" do
    chart # warm up
    before = count_queries { chart }
    5.times { |i| add_person("Extra #{i}", team: teams(:production)) }
    assert_equal before, count_queries { chart }
  end

  test "a person has only the allowed fields" do
    allowed = %w[@id @name @job_title @department @team @manages @manager @reports]
    assert_empty chart.person(cm(:emp_a1).id).instance_variables.map(&:to_s) - allowed
  end
end
