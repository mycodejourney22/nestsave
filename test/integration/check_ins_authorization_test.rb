require "test_helper"

# Who can see and do what. Privacy is the most important part.
class CheckInsAuthorizationTest < ActionDispatch::IntegrationTest
  include OrgChartTestHelper
  include CheckInTestHelper

  setup do
    Rack::Attack.reset!
    travel_to Date.new(2027, 1, 10)
    @slug = "studio-a"
    @admin, @hr, @manager, @james, @lucy = users(:admin_a, :hr_a, :manager_a, :emp_a1, :emp_a2)
    open_month!
    @james_ci = log!(check_in_for(:emp_a1), @manager)
    @lucy_ci  = log!(check_in_for(:emp_a2), @manager, going_well: "Lucy only text")
    @hr_ci    = check_in_for(:hr_a)
  end

  def path(rest = "") = "/#{@slug}/check_ins#{rest}"
  def assert_denied = assert_redirected_to(root_path)

  def get_ok(url)
    get url
    assert_response :success, url
    response.body
  end

  def everything(check_in = @james_ci)
    ["", "/team", "/tracker", "/tracker/#{cm(:manager_a).id}", "/#{check_in.id}", "/#{check_in.id}/edit"].map { |p| path(p) } +
      ["/#{@slug}/employee/dashboard", "/#{@slug}/admin/dashboard", "/#{@slug}/employee/notifications"]
  end

  test "an employee sees their own notes, never a private note or anyone else's" do
    sign_in @james
    assert_match SHARED_TEXT, get_ok(path)
    assert_match SHARED_TEXT, get_ok(path("/#{@james_ci.id}"))
    everything.each do |url|
      get url
      assert_no_match(/#{SECRET}|Lucy only text|Lucy Park/, response.body, url)
    end
    [path("/#{@lucy_ci.id}"), path("/tracker"), path("/tracker/#{cm(:manager_a).id}"), path("/tracker.csv"), path("/#{@james_ci.id}/edit")].each do |url|
      get url
      assert_denied
    end
    %w[confirm dispute cancel log].each do |action|
      patch path("/#{@lucy_ci.id}/#{action}"), params: { dispute_note: "x", cancelled_reason: "x", check_in: log_params }
      assert_denied
    end
    assert @lucy_ci.reload.logged? && !@lucy_ci.disputed?
  end

  test "a manager sees only check-ins they hold, and their own as a report" do
    log!(@hr_ci, @admin, going_well: "HR only text")
    sign_in @manager
    body = get_ok(path("/#{@james_ci.id}"))
    assert_match SHARED_TEXT, body
    assert_match SECRET, body
    body = get_ok(path("/team"))
    assert_match "James Miller", body
    assert_no_match "Michael Obi", body
    [path("/#{@hr_ci.id}"), path("/tracker"), path("/#{check_in_for(:emp_other_team).id}")].each { |url| get url; assert_denied }
  end

  test "HR sees every status and no notes on any page" do
    CheckIns::DisputeService.call(check_in: @james_ci, user: @james, note: "Dispute words")
    sign_in @hr
    body = get_ok(path("/tracker"))
    assert_match "Tunde Manager", body
    assert_match "Disputed", body
    assert_match "Notes are private", get_ok(path("/#{@james_ci.id}"))
    everything.each do |url|
      get url
      assert_no_match(/#{SECRET}|Dispute words|Lucy only text/, response.body, url)
      assert_no_match SHARED_TEXT, response.body, url
    end
    get path("/#{@james_ci.id}/edit")
    assert_denied
  end

  test "HR reads their own check-in, without the private note" do
    log!(@hr_ci, @admin)
    sign_in @hr
    body = get_ok(path("/#{@hr_ci.id}"))
    assert_match SHARED_TEXT, body
    assert_no_match SECRET, body
  end

  test "super admins read everything, but can't change pairs they aren't in" do
    sign_in @admin
    body = get_ok(path("/#{@james_ci.id}"))
    assert_match SHARED_TEXT, body
    assert_match SECRET, body
    get path("/#{@james_ci.id}/edit")
    assert_denied
    patch path("/#{@james_ci.id}"), params: { check_in: { going_well: "Hacked" } }
    assert_denied
    patch path("/#{@james_ci.id}/confirm")
    assert_denied
    assert_equal "Shared wins text", @james_ci.reload.going_well
  end

  test "a super admin who is the report never sees the private note about them" do
    second = add_person("Second Super", role: "super_admin")
    open_month!
    check_in = log!(CheckIn.find_by!(report_membership: second), @admin)
    sign_in second.user
    [path, path("/#{check_in.id}"), path("/tracker")].each { |url| assert_no_match SECRET, get_ok(url), url }
    assert_match SECRET, get_ok(path("/#{@james_ci.id}"))
  end

  test "company A can't see company B's check-ins" do
    b = companies(:studio_b)
    open_month!(company: b)
    other = CheckIn.find_by!(company: b)
    [@admin, @hr].each do |user|
      sign_in user
      get path("/#{other.id}")
      assert_denied
      get path("/tracker/#{other.manager_membership_id}")
      assert_denied
      assert_no_match(/Bella HR|Ben Employee/, get_ok(path("/tracker")))
    end
    sign_in users(:hr_b)
    get "/studio-b/check_ins/#{@james_ci.id}"
    assert_denied
  end

  test "View as an employee: only that view, nothing of the manager side, view-only" do
    log!(@hr_ci, @admin)
    sign_in @admin
    post "/#{@slug}/view_as", params: { role: "employee" }
    assert_match "view-only", get_ok(path)
    everything(@hr_ci).each do |url|
      get url
      assert_no_match(/#{SECRET}|James Miller|Hana HR/, response.body, url)
    end
    [path("/team"), path("/tracker"), path("/#{@hr_ci.id}"), path("/#{@james_ci.id}")].each { |url| get url; assert_denied }
  end

  test "View as HR: status only, and nothing can be changed" do
    sign_in @admin
    post "/#{@slug}/view_as", params: { role: "hr_admin" }
    body = get_ok(path("/#{@james_ci.id}"))
    assert_no_match SECRET, body
    assert_no_match SHARED_TEXT, body
    patch path("/#{@hr_ci.id}/log"), params: { check_in: log_params }
    assert_denied
    patch path("/#{@hr_ci.id}/cancel"), params: { cancelled_reason: "x" }
    assert_denied
    patch path("/settings"), params: { company: { check_in_reminder_day: 5 } }
    assert_denied
    assert @hr_ci.reload.due?
  end

  test "an employee whom HR made someone's manager gets the manager side" do
    assert set_line(cm(:emp_other_team), cm(:emp_a1)).success?
    CheckIns::ReassignService.call(company: companies(:studio_a))
    sign_in @james
    assert_match "Michael Obi", get_ok(path("/team"))
    patch path("/#{check_in_for(:emp_other_team).id}/log"), params: { check_in: log_params }
    assert check_in_for(:emp_other_team).logged?
  end

  # ── Screens ────────────────────────────────────────────────────

  test "log, confirm, edit and dispute through the pages" do
    CheckIn.where(id: @james_ci.id).update_all(status: "due", held_on: nil, format: nil, going_well: nil)
    sign_in @manager
    body = get_ok(path("/#{@james_ci.id}/edit"))
    assert_match "Only you and the owner see this", body
    assert_no_match "Key results discussed", body
    patch path("/#{@james_ci.id}/log"), params: { check_in: log_params(agreed_actions: "", blockers: "Kept my typing") }
    assert_response :unprocessable_entity
    assert_match "Agreed actions are required", response.body
    assert_match "Kept my typing", response.body
    assert_select "form[action$='/log']"
    patch path("/#{@james_ci.id}/log"), params: { check_in: log_params }
    assert_redirected_to path("/#{@james_ci.id}")

    sign_in @james
    assert_select "form[action$='/confirm']" if get_ok(path)
    assert_select "#my_check_in", /Read and confirm/ if get_ok("/#{@slug}/employee/dashboard")
    patch path("/#{@james_ci.id}/dispute"), params: { dispute_note: "Wrong date" }
    assert @james_ci.reload.disputed?
    patch path("/#{@james_ci.id}/confirm")
    assert @james_ci.reload.confirmed?
    post path("/request")
    assert_equal "Tunde Manager has been asked for a check-in.", flash[:notice]
    assert_match "You asked for a check-in on 10 Jan 2027", get_ok(path)
  end

  test "the team page shows progress, last month's actions and missed ones to log late" do
    travel_to Date.new(2027, 2, 1)
    CheckIn.where(id: @lucy_ci.id).update_all(status: "due")
    CheckIns::ReminderService.call
    sign_in @manager
    body = get_ok(path("/team"))
    assert_match "0 of 2 done for February · 27 days left", body
    assert_match "Agreed actions from January", body
    assert_match "Log Lucy Park&#39;s check-in", body
    assert_match "2 check-ins to hold this month", get_ok("/#{@slug}/employee/dashboard")
  end

  test "the owner's check-ins page is their team, with key results on the form" do
    sign_in @admin
    get path
    assert_redirected_to path("/team")
    assert_match key_results(:a_manager_turnaround).title, get_ok(path("/#{check_in_for(:manager_a).id}/edit"))
  end

  test "the tracker's grid, attention list, CSV and settings" do
    CheckIn.where(id: @lucy_ci.id).update_all(logged_at: 6.days.ago)
    sign_in @admin
    get_ok(path("/tracker"))
    assert_select "#tracker_grid tbody tr", 2
    assert_select "#tracker_grid tbody tr:first-child", /Sam Super.*0\/3/m
    assert_select "#tracker_grid tbody tr:last-child", /Tunde Manager.*2\/2/m
    assert_match "Tunde Manager and Lucy Park", response.body
    assert_match "James Miller", get_ok(path("/tracker/#{cm(:manager_a).id}"))
    assert_match "Tunde Manager,\"\",\"\",\"\",\"\",\"\",2 of 2", get_ok(path("/tracker.csv"))
    patch path("/settings"), params: { company: { check_in_reminder_day: 12, check_ins_enabled: "0" } }
    assert_equal [12, false], companies(:studio_a).reload.values_at(:check_in_reminder_day, :check_ins_enabled)
    assert_match "Check-ins are turned off", get_ok(path("/tracker"))
  end

  test "pending actions: missed and disputed for super admins, no manager for HR" do
    CheckIns::DisputeService.call(check_in: @james_ci, user: @james, note: "No")
    travel_to Date.new(2027, 2, 1)
    CheckIns::MonthEndService.call(company: companies(:studio_a))
    sign_in @admin
    body = get_ok("/#{@slug}/admin/dashboard")
    assert_match "3 check-ins missed last month", body
    assert_match "1 check-in disputed", body
    sign_in @hr
    assert_no_match(/missed last month|check-in disputed|no manager for check-ins/, get_ok("/#{@slug}/admin/dashboard"))
    cm(:admin_a).update_columns(status: "suspended")
    assert_match "3 people with no manager for check-ins", get_ok("/#{@slug}/admin/dashboard")
  end

  test "the tracker's query count doesn't grow with the number of people" do
    all_unconfirmed = -> { CheckIn.where(month: JAN).update_all(status: "logged", logged_at: 6.days.ago, held_on: JAN) }
    all_unconfirmed.call
    sign_in @admin
    get_ok(path("/tracker"))
    before = count_queries { get path("/tracker") }
    8.times do |n|
      team = Team.create!(company: companies(:studio_a), name: "Team #{n}")
      add_person("Manager #{n}", role: "team_manager", manages: team)
      add_person("Person #{n}", team: team)
    end
    open_month!
    all_unconfirmed.call
    assert_equal before, count_queries { get path("/tracker") }
    assert_select "#tracker_grid tbody tr", 10
  end
end
