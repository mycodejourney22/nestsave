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
end
