require "test_helper"

# The "Needs your attention" list is one partial: rendered on the dashboard and
# re-rendered by turbo_stream.replace("pending_actions") after approve/decline.
class DashboardPendingActionsTest < ActionDispatch::IntegrationTest
  setup { Rack::Attack.reset! }

  test "dashboard renders the pending actions partial with the turbo stream target" do
    # Recruitment fixtures include a "new" application; clear it so nothing is pending.
    JobApplication.where(stage: "new").update_all(stage: "shortlisted")
    # Design has no team manager in the fixtures, which is also an action for HR.
    company_memberships(:emp_other_team).update!(role: "team_manager")
    sign_in users(:hr_a)
    get "/studio-a/admin/dashboard"
    assert_response :success
    assert_select "#pending_actions", 1
    assert_select "#pending_actions", text: /All caught up/
  end

  test "partial renders approvable and link actions from build_pending_actions keys" do
    actions = [
      { type: :advance, priority: :high, name: "Ada Okafor", description: "Salary advance · £500.00",
        sub: "3 month repayment", time: 2.hours.ago, approvable: true,
        approve_path: "/studio-a/approve", decline_path: "/studio-a/decline" },
      { type: :review, priority: :medium, name: "James Miller", description: "Performance review awaiting sign-off",
        sub: "2026 Year-end", time: 1.hour.ago, approvable: false,
        action_label: "Review", action_path: "/studio-a/admin/performance_reviews/1" }
    ]
    html = ApplicationController.render(partial: "admin/dashboard/pending_actions",
                                        locals: { pending_actions: actions })
    doc = Nokogiri::HTML(html)

    assert_equal 1, doc.css("#pending_actions").size
    assert_includes html, "Ada Okafor"
    assert_includes html, "Salary advance · £500.00"
    assert doc.at_css('a[href="/studio-a/approve"]')
    assert doc.at_css('a[href="/studio-a/decline"]')
    assert_includes html, "James Miller"
    assert doc.at_css('a[href="/studio-a/admin/performance_reviews/1"]')
    assert_match(/Needs your attention\s*<span[^>]*>\s*2\s*</m, html)
  end
end
