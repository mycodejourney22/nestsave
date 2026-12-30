require "test_helper"
require "recruitment_test_helper"

class JobOpeningsTest < ActionDispatch::IntegrationTest
  include RecruitmentTestHelper

  setup do
    Rack::Attack.reset!
    @company = companies(:studio_a)
    @slug    = @company.slug
    sign_in users(:hr_a)
  end

  def complete_params(overrides = {})
    { title: "Studio assistant", studio_ids: [teams(:production).id], employment_type: "part_time",
      summary: "Keep the studio running.", description: "About.", responsibilities: "- Tidy",
      requirements: "- Care", closes_on: 20.days.from_now.to_date.to_s }.merge(overrides)
  end

  # ── Create / publish ─────────────────────────────────────────

  test "HR can create a draft with only a title; the slug comes from the title" do
    post "/#{@slug}/admin/job_openings", params: { commit: "draft", job_opening: { title: "Photo Retoucher!" } }
    opening = @company.job_openings.find_by!(title: "Photo Retoucher!")
    assert opening.draft?
    assert_equal "photo-retoucher", opening.slug
    assert_equal users(:hr_a).id, opening.created_by
    assert_redirected_to "/#{@slug}/admin/job_openings/#{opening.id}/edit"
  end

  test "slugs are unique per company among kept openings" do
    post "/#{@slug}/admin/job_openings", params: { commit: "draft", job_opening: { title: "Junior designer" } }
    assert_equal "junior-designer-2", @company.job_openings.where(title: "Junior designer").where.not(id: job_openings(:prod_designer).id).sole.slug

    # Another company can use the same slug.
    b = companies(:studio_b).job_openings.create!(title: "Junior designer")
    assert_equal "junior-designer", b.slug
  end

  test "publishing lists every missing field" do
    post "/#{@slug}/admin/job_openings", params: { commit: "publish", job_opening: { title: "Half done" } }
    assert_response :unprocessable_entity
    opening = @company.job_openings.find_by!(title: "Half done")
    assert opening.draft?, "it is still saved as a draft"
    %w[Studios Summary Description Responsibilities Requirements].each { |f| assert_includes response.body, "#{f} can&#39;t be blank" }
    assert_includes response.body, "Employment type can&#39;t be blank"
  end

  test "publishing fails when the closing date is in the past" do
    opening = @company.job_openings.create!(complete_params(closes_on: 1.day.ago.to_date))
    patch "/#{@slug}/admin/job_openings/#{opening.id}/publish"
    assert opening.reload.draft?
    assert_match(/Closes on must be in the future/, flash[:alert])
  end

  test "publish from the form sets opened_at and the role appears on the careers page" do
    post "/#{@slug}/admin/job_openings", params: { commit: "publish", job_opening: complete_params }
    opening = @company.job_openings.find_by!(title: "Studio assistant")
    assert opening.open?
    assert opening.opened_at.present?
    assert_redirected_to "/#{@slug}/admin/job_openings/#{opening.id}"

    sign_out :user
    get "/#{@slug}/careers"
    assert_includes response.body, "Studio assistant"
  end

  test "open until filled clears the closing date" do
    post "/#{@slug}/admin/job_openings",
         params: { commit: "publish", job_opening: complete_params(open_until_filled: "1") }
    assert_nil @company.job_openings.find_by!(title: "Studio assistant").closes_on
  end

  test "the form renders for a new opening, a draft, an open and a closed role" do
    get "/#{@slug}/admin/job_openings/new"
    assert_response :success
    assert_select "button[value=publish]", text: "Publish to careers page"

    get "/#{@slug}/admin/job_openings/#{job_openings(:draft_role).id}/edit"
    assert_select "#job_opening_slug:not([readonly])"
    assert_includes response.body, "Delete draft"

    get "/#{@slug}/admin/job_openings/#{job_openings(:prod_designer).id}/edit"
    assert_select "#job_opening_slug[readonly]"
    assert_includes response.body, "Locked after publishing"
    assert_includes response.body, "This role is live on your careers page."
    assert_includes response.body, "Close opening"

    get "/#{@slug}/admin/job_openings/#{job_openings(:closed_role).id}/edit"
    assert_includes response.body, "This role is closed and not on the careers page."
  end

  # ── Slug locking ─────────────────────────────────────────────

  test "the slug is editable in draft and locked after publishing, even if sent in params" do
    draft = job_openings(:draft_role)
    patch "/#{@slug}/admin/job_openings/#{draft.id}", params: { commit: "draft", job_opening: { slug: "My New Slug" } }
    assert_equal "my-new-slug", draft.reload.slug

    open = job_openings(:prod_designer)
    patch "/#{@slug}/admin/job_openings/#{open.id}", params: { job_opening: { title: "Junior designer (2027)", slug: "hijack" } }
    open.reload
    assert_equal "junior-designer", open.slug
    assert_equal "Junior designer (2027)", open.title
  end

  test "editing a live role can't blank a required field" do
    open = job_openings(:prod_designer)
    patch "/#{@slug}/admin/job_openings/#{open.id}", params: { job_opening: { summary: "" } }
    assert_response :unprocessable_entity
    assert_equal "Help our team.", open.reload.summary
  end

  test "status, company and timestamps can't be set through params" do
    draft = job_openings(:draft_role)
    patch "/#{@slug}/admin/job_openings/#{draft.id}",
          params: { job_opening: { status: "open", company_id: companies(:studio_b).id, opened_at: Time.current } }
    draft.reload
    assert draft.draft?
    assert_equal @company.id, draft.company_id
    assert_nil draft.opened_at
  end

  # ── Delete / close / reopen / duplicate ───────────────────────

  test "deleting an opening with applications is refused" do
    opening = job_openings(:prod_designer)
    delete "/#{@slug}/admin/job_openings/#{opening.id}"
    assert_nil opening.reload.deleted_at
    assert_equal "This opening has applicants. Close it instead so their history is kept.", flash[:alert]
  end

  test "deleting a draft with none soft-deletes it" do
    draft = job_openings(:draft_role)
    delete "/#{@slug}/admin/job_openings/#{draft.id}"
    assert draft.reload.deleted_at.present?
    get "/#{@slug}/admin/job_openings/#{draft.id}"
    assert_redirected_to root_path
  end

  test "close and reopen change status and public visibility, leaving applications untouched" do
    opening = job_openings(:prod_designer)
    stages = opening.job_applications.pluck(:id, :stage)

    patch "/#{@slug}/admin/job_openings/#{opening.id}/close"
    assert opening.reload.closed?
    assert opening.closed_at.present?
    sign_out :user
    get "/#{@slug}/careers/junior-designer"
    assert_response :not_found

    sign_in users(:hr_a)
    opened_at = opening.opened_at
    patch "/#{@slug}/admin/job_openings/#{opening.id}/reopen"
    opening.reload
    assert opening.open?
    assert_nil opening.closed_at
    assert_equal opened_at.to_i, opening.opened_at.to_i
    assert_equal stages.sort, opening.job_applications.pluck(:id, :stage).sort
    sign_out :user
    get "/#{@slug}/careers/junior-designer"
    assert_response :success
  end

  test "reopening needs a future or blank closing date" do
    closed = job_openings(:closed_role)
    closed.update_columns(closes_on: 3.days.ago.to_date)
    patch "/#{@slug}/admin/job_openings/#{closed.id}/reopen"
    assert closed.reload.closed?
    assert_match(/future/, flash[:alert])
  end

  test "duplicate creates a draft copy with no applications and a new slug" do
    source = job_openings(:prod_designer)
    post "/#{@slug}/admin/job_openings/#{source.id}/duplicate"
    copy = @company.job_openings.find_by!(title: "Junior designer (copy)")
    assert copy.draft?
    assert_equal "junior-designer-copy", copy.slug
    assert_nil copy.opened_at
    assert_equal source.responsibilities, copy.responsibilities
    assert_equal source.salary_max, copy.salary_max
    assert_empty copy.job_applications
    assert_redirected_to "/#{@slug}/admin/job_openings/#{copy.id}/edit"
  end

  test "preview works for drafts, inside the admin layout" do
    draft = job_openings(:draft_role)
    get "/#{@slug}/admin/job_openings/#{draft.id}/preview"
    assert_response :success
    assert_includes response.body, "Preview, not live"
    assert_includes response.body, "Draft role"
  end

  # ── Lists and board ──────────────────────────────────────────

  test "openings list shows tabs, counts and the passed-closing-date warning" do
    get "/#{@slug}/admin/job_openings"
    assert_response :success
    assert_includes response.body, "Open · 3"
    assert_includes response.body, "Drafts · 1"
    assert_includes response.body, "Closed · 1"
    assert_includes response.body, "Closing date passed"
    assert_match(/1 new · 1 in progress/, response.body)

    get "/#{@slug}/admin/job_openings", params: { status: "draft" }
    assert_includes response.body, "Not published yet"
  end

  test "board puts cards in the right columns and turns stale ones amber" do
    get "/#{@slug}/admin/job_openings/#{job_openings(:prod_designer).id}"
    assert_response :success
    doc = Nokogiri::HTML(response.body)
    columns = doc.css("section[aria-label]").to_h { |s| [s["aria-label"], s.text] }
    assert_includes columns["New"], "Ben Stone"
    assert_includes columns["Shortlisted"], "Ada Okafor"
    assert_not_includes columns["New"], "Ada Okafor"

    # Ben has been in "new" for 9 days (> 7): amber.
    ben_card = doc.css("article").find { |a| a.text.include?("Ben Stone") }
    assert_includes ben_card.at_css("[data-stale]")["class"], "text-amber-600"
    ada_card = doc.css("article").find { |a| a.text.include?("Ada Okafor") }
    assert_equal "false", ada_card.at_css("[data-stale]")["data-stale"]
    assert_includes ben_card.text, "Referral · Ada O."
  end

  test "board cards show when the application came in, in the company's time zone" do
    companies(:studio_a).update!(timezone: "West Central Africa")
    job_applications(:ben_prod_new).update!(created_at: Time.utc(2026, 12, 29, 23, 30))
    get "/#{@slug}/admin/job_openings/#{job_openings(:prod_designer).id}"
    assert_select "article time[data-controller='local-time'][datetime='2026-12-29T23:30:00Z']", text: "30 Dec, 00:30"
  end

  test "list view and candidate page show when the application came in" do
    companies(:studio_a).update!(timezone: "West Central Africa")
    app = job_applications(:ben_prod_new)
    app.update!(created_at: Time.utc(2026, 12, 31, 23, 30))
    ["/#{@slug}/admin/job_applications", "/#{@slug}/admin/job_applications/#{app.id}"].each do |path|
      get path
      assert_select "time[data-local-time-year-value='true'][datetime='2026-12-31T23:30:00Z']", text: "1 Jan 2027, 00:30"
    end
  end

  test "general board lists applications without an opening" do
    get "/#{@slug}/admin/job_openings/general"
    assert_response :success
    assert_includes response.body, "General applications"
    assert_includes response.body, "Ada Okafor"
    assert_not_includes response.body, "Ben Stone"
  end

  test "moving from the board records the change; Unsuccessful without a reason goes to the candidate page" do
    app = job_applications(:ben_prod_new)
    patch "/#{@slug}/admin/job_applications/#{app.id}/move_stage", params: { stage: "shortlisted", return_to: "board" }
    assert_redirected_to "/#{@slug}/admin/job_openings/#{app.job_opening_id}"
    assert_equal "shortlisted", app.reload.stage

    patch "/#{@slug}/admin/job_applications/#{app.id}/move_stage", params: { stage: "unsuccessful", return_to: "board" }
    assert_redirected_to "/#{@slug}/admin/job_applications/#{app.id}?stage=unsuccessful"
    assert_equal "shortlisted", app.reload.stage
  end

  test "candidate page, list view and CSV render" do
    app = attach_cv(job_applications(:ada_prod))
    get "/#{@slug}/admin/job_applications/#{app.id}", params: { stage: "unsuccessful" }
    assert_response :success
    assert_includes response.body, "Available once the candidate is Hired"
    assert_includes response.body, "Also applied for"
    assert_select "iframe[src*='disposition=inline']"

    get "/#{@slug}/admin/job_applications", params: { stage: "active", q: "ada" }
    assert_response :success
    assert_includes response.body, "Ada Okafor"
    assert_not_includes response.body, "Ben Stone"

    get "/#{@slug}/admin/job_applications.csv", params: { job_opening_id: job_openings(:prod_designer).id }
    assert_response :success
    assert_equal "text/csv", response.media_type
    assert_includes response.body, "Ada Okafor"
    assert_not_includes response.body, "Cara Lee"
  end

  test "rate saves 1 to 5 only" do
    app = job_applications(:ben_prod_new)
    patch "/#{@slug}/admin/job_applications/#{app.id}/rate", params: { rating: 5 }
    assert_equal 5, app.reload.rating
    patch "/#{@slug}/admin/job_applications/#{app.id}/rate", params: { rating: 9 }
    assert_equal 5, app.reload.rating
  end

  test "Add a CV creates a candidate and first note, and reuses an existing person" do
    assert_difference -> { Candidate.count } => 1, -> { JobApplication.count } => 1 do
      post "/#{@slug}/admin/candidates", params: { candidate: {
        first_name: "Rachel", last_name: "Hughes", email: "rachel@example.test",
        job_opening_id: job_openings(:prod_designer).id, stage: "new", source: "referral",
        source_detail: "Ada Okafor", note: "Recommended by Ada", consent: "1", cv: pdf_upload } }
    end
    app = JobApplication.order(:created_at).last
    assert_redirected_to "/#{@slug}/admin/job_applications/#{app.id}"
    assert_equal users(:hr_a).id, app.added_by
    assert_equal "Recommended by Ada", app.notes.sole.body
    assert_equal "referral", app.source

    assert_no_difference -> { Candidate.count } do
      post "/#{@slug}/admin/candidates", params: { candidate: {
        first_name: "Ada", last_name: "Okafor", email: "ada@example.test",
        job_opening_id: job_openings(:design_editor).id, stage: "shortlisted", source: "email", consent: "1" } }
    end
    assert_equal 3, candidates(:ada).job_applications.count
  end

  test "Add a CV needs consent and shows the duplicate notice on error" do
    post "/#{@slug}/admin/candidates", params: { candidate: {
      first_name: "Ada", last_name: "Okafor", email: "ada@example.test", source: "email", consent: "0" } }
    assert_response :unprocessable_entity
    assert_includes response.body, "We already have this person."
  end

  test "scheduling an interview moves an early application to Interviewing" do
    app = job_applications(:ben_prod_new)
    post "/#{@slug}/admin/job_applications/#{app.id}/interviews",
         params: { interview: { scheduled_at: 2.days.from_now.strftime("%Y-%m-%dT%H:%M"), mode: "video",
                                interviewer_id: users(:manager_a).id } }
    assert_equal "interviewing", app.reload.stage
    assert_equal users(:manager_a), app.interviews.sole.interviewer
    assert Notification.exists?(user: users(:manager_a), title: "Interview: Ben Stone (Junior designer)")

    post "/#{@slug}/admin/job_applications/#{app.id}/interviews",
         params: { interview: { scheduled_at: 3.days.from_now.iso8601, interviewer_id: users(:emp_a1).id } }
    assert_equal 1, app.interviews.count
  end

  test "deleting a candidate soft-deletes them and purges the CV" do
    app = attach_cv(job_applications(:ada_prod))
    delete "/#{@slug}/admin/candidates/#{app.candidate_id}"
    assert candidates(:ada).reload.deleted_at.present?
    assert app.reload.deleted_at.present?
  end

  test "careers settings turn the page on and off" do
    patch "/#{@slug}/admin/careers_settings", params: { company: { careers_page_enabled: "0", careers_intro: "Hi" } }
    assert_not @company.reload.careers_page_enabled?
    get "/#{@slug}/admin/job_openings"
    assert_includes response.body, "Careers page is off."
  end

  test "dashboard shows new applications to review" do
    get "/#{@slug}/admin/dashboard"
    assert_includes response.body, "1 new application to review"
  end

  test "HR sidebar shows the Recruitment section with the new count" do
    get "/#{@slug}/admin/job_openings"
    assert_select "nav a", text: /Job openings\s*1 new/
    assert_select "nav a", text: /Add a CV/
  end

  test "convert to employee goes through the invite form, then links the profile and copies the CV" do
    app = attach_cv(job_applications(:ada_prod))
    get "/#{@slug}/admin/job_applications/#{app.id}/convert_to_employee"
    assert_redirected_to "/#{@slug}/admin/job_applications/#{app.id}"   # not hired yet

    app.update!(stage: "hired")
    get "/#{@slug}/admin/job_applications/#{app.id}/convert_to_employee"
    assert_redirected_to "/#{@slug}/admin/company_memberships/new?job_application_id=#{app.id}"
    follow_redirect!
    assert_select "input[name='company_membership[full_name]'][value='Ada Okafor']"
    assert_select "input[name='company_membership[job_title]'][value='Junior designer']"

    post "/#{@slug}/admin/company_memberships", params: {
      job_application_id: app.id,
      company_membership: { full_name: "Ada Okafor", email: "ada@example.test", job_title: "Junior designer",
                            team_id: teams(:production).id, employment_type: "full_time",
                            employment_start_date: Date.current.to_s, initial_salary: "2000" }
    }
    assert_redirected_to "/#{@slug}/admin/job_applications/#{app.id}"
    profile = app.reload.employee_profile
    assert profile
    assert_equal ["CV"], profile.documents.map(&:title)

    get "/#{@slug}/admin/job_applications/#{app.id}"
    assert_includes response.body, "View employee profile"
  end

  # ── Studios ──────────────────────────────────────────────────

  test "the form saves ticked studios, all studios, and clears them when none are ticked" do
    draft = job_openings(:draft_role)
    get "/#{@slug}/admin/job_openings/#{draft.id}/edit"
    assert_select "input[type=checkbox][name='job_opening[studio_ids][]'][value='#{teams(:production).id}'][checked]"

    patch "/#{@slug}/admin/job_openings/#{draft.id}",
          params: { commit: "draft", job_opening: { studio_ids: ["", teams(:production).id, teams(:design).id] } }
    assert_equal %w[Design Production], draft.reload.teams.order(:name).map(&:name)

    patch "/#{@slug}/admin/job_openings/#{draft.id}", params: { commit: "draft", job_opening: { all_teams: "1", studio_ids: [""] } }
    assert draft.reload.all_teams?

    patch "/#{@slug}/admin/job_openings/#{draft.id}", params: { commit: "draft", job_opening: { all_teams: "0", studio_ids: [""] } }
    assert_not draft.reload.all_teams?
    assert_empty draft.teams
  end

  test "Add a CV for a role at several studios needs a studio from that role" do
    opening = job_openings(:prod_designer)
    opening.update!(studio_ids: [teams(:production).id, teams(:design).id])
    base = { first_name: "Kemi", last_name: "Ade", email: "kemi@example.test", job_opening_id: opening.id,
             stage: "new", source: "referral", consent: "1" }

    assert_no_difference "JobApplication.count" do
      post "/#{@slug}/admin/candidates", params: { candidate: base }
    end
    assert_includes response.body, "Choose the studio they&#39;re applying to."

    post "/#{@slug}/admin/candidates", params: { candidate: base.merge(team_id: teams(:design).id) }
    app = Candidate.find_by_email(@company, "kemi@example.test").job_applications.sole
    assert_equal teams(:design), app.team
  end
end
