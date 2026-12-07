require "test_helper"

class JobOpeningTest < ActiveSupport::TestCase
  test "publicly_open excludes drafts, closed and expired openings and other companies' deleted ones" do
    open = companies(:studio_a).job_openings.publicly_open.pluck(:slug)
    assert_equal %w[junior-designer video-editor].sort, open.sort

    job_openings(:design_editor).update_columns(deleted_at: Time.current)
    assert_equal ["junior-designer"], companies(:studio_a).job_openings.publicly_open.pluck(:slug)
  end

  test "an opening closing today is still public" do
    job_openings(:prod_designer).update_columns(closes_on: Date.current)
    assert job_openings(:prod_designer).reload.publicly_visible?
  end

  test "salary_display" do
    o = job_openings(:prod_designer)
    assert_equal "£24,000 – £28,000 a year", o.salary_display
    o.salary_min = nil
    assert_equal "Up to £28,000 a year", o.salary_display
    o.salary_min, o.salary_max, o.salary_period = 12.5, nil, "hour"
    assert_equal "From £12.50 an hour", o.salary_display
    o.salary_min = nil
    assert_nil o.salary_display
  end

  test "closing_display and meta_line" do
    o = job_openings(:prod_designer)
    o.closes_on = Date.new(2026, 12, 20)
    assert_equal "Closes 20 Dec 2026", o.closing_display
    assert_equal "Production · Full time · On-site, Manchester", o.meta_line
    o.closes_on = nil
    assert_equal "Open until filled", o.closing_display
  end

  test "salary max must not be below min" do
    o = job_openings(:prod_designer)
    o.salary_max = 1000
    assert_not o.valid?
    assert o.errors[:salary_max].any?
  end

  test "studios: chosen ones, or all; publishing needs at least one" do
    o = job_openings(:draft_role)
    o.update!(studio_ids: [])
    assert_empty o.reload.teams
    assert_includes o.missing_publish_fields, :teams

    o.update!(studio_ids: [teams(:design).id, teams(:production).id])
    assert_equal %w[Design Production], o.reload.available_teams.map(&:name)
    assert_equal "Design, Production", o.studios_label

    o.update!(all_teams: true)
    assert_empty o.reload.teams, "all studios doesn't keep a list"
    assert_equal "All studios", o.studios_label
    assert_not_includes o.missing_publish_fields, :teams
  end

  test "a failed save doesn't change the studios" do
    o = job_openings(:prod_designer)
    assert_not o.update(studio_ids: [teams(:design).id], title: "")
    assert_equal [teams(:production)], o.reload.teams
  end

  test "another company's team can't be a studio" do
    o = job_openings(:draft_role)
    assert_not o.update(studio_ids: [teams(:b_team).id])
    assert o.errors[:teams].any?
  end

  test "for_team includes all-studios openings" do
    job_openings(:design_editor).update!(all_teams: true)
    ids = companies(:studio_a).job_openings.for_team(teams(:production).id).pluck(:id)
    assert_includes ids, job_openings(:prod_designer).id
    assert_includes ids, job_openings(:design_editor).id
  end
end
