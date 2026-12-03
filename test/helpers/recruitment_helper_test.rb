require "test_helper"

class RecruitmentHelperTest < ActionView::TestCase
  include RecruitmentHelper

  test "format_job_text escapes HTML" do
    html = format_job_text("Hello <script>alert(1)</script>\n- <b>bold</b>")
    assert_not_includes html, "<script>"
    assert_includes html, "&lt;script&gt;alert(1)&lt;/script&gt;"
    assert_includes html, "<li>&lt;b&gt;bold&lt;/b&gt;</li>"
  end

  test "format_job_text turns '- ' lines into a list and blank lines into paragraphs" do
    html = format_job_text("Intro line\n- One\n- Two\n\nSecond paragraph\nwith a break")
    doc = Nokogiri::HTML.fragment(html)
    assert_equal ["One", "Two"], doc.css("ul li").map(&:text)
    assert_equal 2, doc.css("p").size
    assert_equal "Intro line", doc.css("p").first.text
    assert doc.css("p").last.at_css("br")
  end

  test "format_job_text handles blank text" do
    assert_equal "", format_job_text(nil)
  end

  test "stage_badge uses the shared colours" do
    assert_includes stage_badge("on_hold"), "bg-amber-100 text-amber-800"
    assert_includes stage_badge("offer"), "Offer made"
  end
end
