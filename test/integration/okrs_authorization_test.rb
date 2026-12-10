require "test_helper"

# Who can reach which OKR screens. The access rules are the most important part.
class OkrsAuthorizationTest < ActionDispatch::IntegrationTest
  setup do
    Rack::Attack.reset!
    travel_to Date.new(2027, 1, 15)
    @slug       = companies(:studio_a).slug
    @period     = okr_periods(:a_q1)
    @company    = objectives(:a_company_active)
    @draft      = objectives(:a_company_draft)
    @hr_obj     = objectives(:a_hr_individual)
    @mgr_obj    = objectives(:a_manager_individual)
    @b_obj      = objectives(:b_company_active)
  end

  teardown { travel_back }

  def assert_denied
    assert_response :redirect
    assert_redirected_to root_path
  end

  def check_in_path(objective, kr)
    "/#{@slug}/okrs/objectives/#{objective.id}/key_results/#{kr.id}/check_ins"
  end

  def every_okr_route
    kr = key_results(:a_on_time)
    [
      [:get,   "/#{@slug}/okrs"],
      [:get,   "/#{@slug}/okrs/objectives"],
      [:get,   "/#{@slug}/okrs/objectives/new"],
      [:post,  "/#{@slug}/okrs/objectives", { objective: { title: "Sneaky", okr_period_id: @period.id } }],
      [:get,   "/#{@slug}/okrs/objectives/#{@company.id}"],
      [:get,   "/#{@slug}/okrs/objectives/#{@company.id}/edit"],
      [:patch, "/#{@slug}/okrs/objectives/#{@company.id}", { objective: { title: "Hacked" } }],
      [:delete, "/#{@slug}/okrs/objectives/#{@draft.id}"],
      [:patch, "/#{@slug}/okrs/objectives/#{@draft.id}/activate"],
      [:patch, "/#{@slug}/okrs/objectives/#{@company.id}/complete"],
      [:patch, "/#{@slug}/okrs/objectives/#{@company.id}/cancel"],
      [:post,  check_in_path(@company, kr), { check_in: { value: "99", confidence: "on_track" } }],
      [:get,   "/#{@slug}/okrs/periods"],
      [:get,   "/#{@slug}/okrs/periods/new"],
      [:post,  "/#{@slug}/okrs/periods", { okr_period: { name: "Sneaky", starts_on: "2027-04-01", ends_on: "2027-06-30" } }],
      [:get,   "/#{@slug}/okrs/periods/#{@period.id}/edit"],
      [:patch, "/#{@slug}/okrs/periods/#{@period.id}", { okr_period: { name: "Hacked" } }],
      [:patch, "/#{@slug}/okrs/periods/#{@period.id}/close"],
      [:get,   "/#{@slug}/okrs/people"],
      [:get,   "/#{@slug}/okrs/people/#{company_memberships(:manager_a).id}"]
    ]
  end

  def assert_untouched
    assert_equal "Deliver every project on time", @company.reload.title
    assert @company.active?
    assert @draft.reload.draft?
    assert @period.reload.open?
    assert_equal "Q1 2027", @period.name
    assert_nil Objective.find_by(title: "Sneaky")
    assert_nil OkrPeriod.find_by(name: "Sneaky")
    assert_equal 0, KeyResultCheckIn.count
  end

  # ── Employees ──────────────────────────────────────────────────

  test "an employee is denied on every OKR route and sees no sidebar item" do
    sign_in users(:emp_a1)
    every_okr_route.each do |verb, path, params|
      send(verb, path, params: params || {})
      assert_denied
    end
    assert_untouched

    get "/#{@slug}/employee/dashboard"
    assert_response :success
    assert_select "a[href^='/#{@slug}/okrs']", count: 0
    assert_no_match(/Objectives|key result/i, response.body.split("</head>", 2).last)
  end

  # ── HR and managers ────────────────────────────────────────────

  test "HR and managers see active company objectives but not drafts" do
    %i[hr_a manager_a].each do |user|
      sign_in users(user)
      get "/#{@slug}/okrs"
      assert_response :success
      assert_match @company.title, response.body
      assert_no_match @draft.title, response.body
      assert_select "a[href='/#{@slug}/okrs']", text: /OKRs/

      get "/#{@slug}/okrs/objectives/#{@company.id}"
      assert_response :success
      get "/#{@slug}/okrs/objectives/#{@draft.id}"
      assert_denied
      sign_out users(user)
    end
  end

  test "a manager can't see HR's OKRs and HR can't see a manager's" do
    sign_in users(:manager_a)
    get "/#{@slug}/okrs?tab=mine"
    assert_match @mgr_obj.title, response.body
    assert_no_match @hr_obj.title, response.body
    get "/#{@slug}/okrs/objectives/#{@hr_obj.id}"
    assert_denied
    get "/#{@slug}/okrs/people/#{company_memberships(:hr_a).id}"
    assert_denied
    get "/#{@slug}/okrs/objectives/#{@company.id}"
    assert_no_match @hr_obj.title, response.body, "supporting objectives list only your own"
    assert_match @mgr_obj.title, response.body
    sign_out users(:manager_a)

    sign_in users(:hr_a)
    get "/#{@slug}/okrs?tab=mine"
    assert_match @hr_obj.title, response.body
    assert_no_match @mgr_obj.title, response.body
    get "/#{@slug}/okrs/objectives/#{@mgr_obj.id}"
    assert_denied
    get "/#{@slug}/okrs/people"
    assert_denied
  end

  test "HR and managers can't create, edit or check in on company objectives" do
    sign_in users(:hr_a)
    get "/#{@slug}/okrs/objectives/#{@company.id}/edit"
    assert_denied
    patch "/#{@slug}/okrs/objectives/#{@company.id}", params: { objective: { title: "Hacked" } }
    assert_denied
    patch "/#{@slug}/okrs/objectives/#{@company.id}/complete"
    assert_denied
    post check_in_path(@company, key_results(:a_on_time)), params: { check_in: { value: "99", confidence: "on_track" } }
    assert_denied
    post "/#{@slug}/okrs/periods", params: { okr_period: { name: "Sneaky", starts_on: "2027-04-01", ends_on: "2027-06-30" } }
    assert_denied

    # Anything HR creates is individual, never company.
    post "/#{@slug}/okrs/objectives", params: { objective: { title: "Sneaky", okr_period_id: @period.id } }
    assert Objective.find_by!(title: "Sneaky").individual?
    Objective.find_by!(title: "Sneaky").destroy
    assert_untouched
  end

  test "a manager sets an objective linked to a company one, activates it and checks in" do
    sign_in users(:manager_a)
    get "/#{@slug}/okrs/objectives/new?period_id=#{@period.id}"
    assert_response :success
    assert_select "select[name='objective[parent_objective_id]'] option", text: /Deliver every project on time/
    assert_select "select[name='objective[parent_objective_id]'] option", text: /Build a team that stays/, count: 0

    post "/#{@slug}/okrs/objectives", params: {
      activate: "1",
      objective: { title: "Train junior editors", okr_period_id: @period.id, parent_objective_id: @company.id,
                   key_results: { "0" => { title: "Editors trained", metric_type: "number", start_value: "0", target_value: "2" },
                                  "1" => { title: "", metric_type: "number" } } }
    }
    obj = Objective.find_by!(title: "Train junior editors")
    assert_redirected_to "/#{@slug}/okrs/objectives/#{obj.id}"
    assert obj.active?
    assert_equal company_memberships(:manager_a), obj.owner_membership
    assert Notification.exists?(user: users(:admin_a), event: "okr_individual_objective_activated")

    kr = obj.key_results.first
    post check_in_path(obj, kr), params: { check_in: { value: "1", confidence: "at_risk", note: "One done" } }
    assert_redirected_to "/#{@slug}/okrs/objectives/#{obj.id}#kr-#{kr.id}"
    assert_equal 50, obj.reload.progress.to_f

    get "/#{@slug}/okrs/objectives/#{obj.id}"
    assert_response :success
    assert_match "One done", response.body
    assert_match "You and the super admin", response.body
  end

  # ── Super admin ────────────────────────────────────────────────

  test "the super admin sees every individual objective but can't edit or check in on one" do
    sign_in users(:admin_a)
    get "/#{@slug}/okrs"
    assert_response :success
    assert_match @draft.title, response.body
    assert_match "Company progress", response.body
    assert_match "People · 2", response.body

    get "/#{@slug}/okrs/people"
    assert_response :success
    assert_match "Tunde Manager", response.body
    assert_match "Hana HR", response.body

    get "/#{@slug}/okrs/people/#{company_memberships(:manager_a).id}"
    assert_response :success
    assert_match @mgr_obj.title, response.body

    get "/#{@slug}/okrs/objectives/#{@mgr_obj.id}"
    assert_response :success
    assert_select "a[href='/#{@slug}/okrs/objectives/#{@mgr_obj.id}/edit']", count: 0
    assert_select "form[action^='/#{@slug}/okrs/objectives/#{@mgr_obj.id}/key_results']", count: 0

    get "/#{@slug}/okrs/objectives/#{@mgr_obj.id}/edit"
    assert_denied
    patch "/#{@slug}/okrs/objectives/#{@mgr_obj.id}", params: { objective: { title: "Hacked" } }
    assert_denied
    post check_in_path(@mgr_obj, key_results(:a_manager_turnaround)), params: { check_in: { value: "6", confidence: "on_track" } }
    assert_denied
    assert_equal "Cut edit turnaround in the Production team", @mgr_obj.reload.title
    assert_equal 0, KeyResultCheckIn.count
  end

  test "the super admin creates a period and a company objective, and activating it notifies HR and managers" do
    sign_in users(:admin_a)
    get "/#{@slug}/okrs/periods/new?preset=quarter"
    assert_response :success
    assert_select "input[name='okr_period[name]'][value='Q2 2027']"
    post "/#{@slug}/okrs/periods", params: { okr_period: { name: "Q2 2027", starts_on: "2027-04-01", ends_on: "2027-06-30" } }
    q2 = OkrPeriod.find_by!(company: companies(:studio_a), name: "Q2 2027")

    post "/#{@slug}/okrs/objectives", params: {
      activate: "1",
      objective: { title: "Grow repeat business", okr_period_id: q2.id,
                   key_results: { "0" => { title: "Referral scheme launched", metric_type: "milestone" } } }
    }
    obj = Objective.find_by!(title: "Grow repeat business")
    assert obj.company?
    assert obj.active?
    assert_equal [users(:hr_a).id, users(:manager_a).id].sort,
                 Notification.where(event: "okr_company_objective_activated").pluck(:user_id).sort

    patch "/#{@slug}/okrs/periods/#{q2.id}/close"
    assert q2.reload.closed?
  end

  test "the super admin's dashboard shows key results at risk" do
    sign_in users(:admin_a)
    get "/#{@slug}/admin/dashboard"
    assert_response :success
    assert_match "2 key results at risk or off track this period", response.body
  end

  test "forms, errors, drafts and the periods page render" do
    sign_in users(:manager_a)
    get "/#{@slug}/okrs/objectives/#{@mgr_obj.id}/edit"
    assert_response :success
    assert_select "input[name='objective[key_results][0][title]'][value='Average edit turnaround in Production']"

    six = (0..5).to_h { |i| [i.to_s, { title: "KR #{i}", metric_type: "number", start_value: "0", target_value: "5" }] }
    patch "/#{@slug}/okrs/objectives/#{@mgr_obj.id}", params: { objective: { key_results: six } }
    assert_response :unprocessable_entity
    assert_match "at most 5", response.body
    assert_select "input[value='KR 5']"

    post "/#{@slug}/okrs/objectives", params: { objective: { title: "Draft idea", okr_period_id: @period.id } }
    draft = Objective.find_by!(title: "Draft idea")
    get "/#{@slug}/okrs?tab=mine"
    assert_match "add at least 1 to activate", response.body
    delete "/#{@slug}/okrs/objectives/#{draft.id}"
    assert draft.reload.deleted?
    sign_out users(:manager_a)

    sign_in users(:admin_a)
    get "/#{@slug}/okrs/periods"
    assert_response :success
    assert_match "2 company · 2 individual", response.body
    get "/#{@slug}/okrs/objectives/#{@draft.id}"
    assert_response :success
    assert_match "Only super admins, while it&#39;s a draft", response.body
  end

  # ── Companies and View as ──────────────────────────────────────

  test "company A's users can't see company B's OKRs" do
    sign_in users(:hr_a)
    get "/#{@slug}/okrs/objectives/#{@b_obj.id}"
    assert_denied
    sign_out users(:hr_a)

    sign_in users(:admin_a) # also super admin of company B
    get "/#{@slug}/okrs/objectives/#{@b_obj.id}"
    assert_denied
    get "/#{@slug}/okrs"
    assert_no_match "Company B secret", response.body
    patch "/#{@slug}/okrs/periods/#{okr_periods(:b_q1).id}/close"
    assert_denied
    assert okr_periods(:b_q1).reload.open?
  end

  test "View as: a super admin previewing as a manager sees only the manager's view, read-only" do
    sign_in users(:admin_a)
    post "/#{@slug}/view_as", params: { role: "team_manager" }

    get "/#{@slug}/okrs"
    assert_response :success
    assert_match @company.title, response.body
    assert_no_match @draft.title, response.body
    assert_no_match "Company progress", response.body
    assert_match "view-only while you preview", response.body

    get "/#{@slug}/okrs?tab=mine"
    assert_no_match @mgr_obj.title, response.body
    get "/#{@slug}/okrs/objectives/#{@mgr_obj.id}"
    assert_denied
    get "/#{@slug}/okrs/people"
    assert_denied
    get "/#{@slug}/okrs/objectives/new"
    assert_denied
    post "/#{@slug}/okrs/objectives", params: { objective: { title: "Sneaky", okr_period_id: @period.id } }
    assert_denied
    assert_untouched

    post "/#{@slug}/view_as", params: { role: "employee" }
    get "/#{@slug}/okrs"
    assert_denied
  end

  test "people who left keep their OKRs, visible to the super admin" do
    company_memberships(:manager_a).update!(status: "left")
    sign_in users(:admin_a)
    get "/#{@slug}/okrs/people"
    assert_match "Tunde Manager", response.body
    assert_match "Left", response.body
    get "/#{@slug}/okrs/objectives/#{@mgr_obj.id}"
    assert_response :success
    assert_match "Left", response.body
  end
end
