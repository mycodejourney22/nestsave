require "test_helper"
require "recruitment_test_helper"

# CVs are personal data: these tests cover who can reach what.
class RecruitmentAuthorizationTest < ActionDispatch::IntegrationTest
  include RecruitmentTestHelper

  setup do
    Rack::Attack.reset!
    @slug    = companies(:studio_a).slug
    @opening = job_openings(:prod_designer)
    @own     = attach_cv(job_applications(:ada_prod))        # manager_a's team, shortlisted
    @new_app = job_applications(:ben_prod_new)              # own team but still "new"
    @other   = attach_cv(job_applications(:cara_design))     # another team
    @general = attach_cv(job_applications(:ada_general))     # general application
    @b_app   = attach_cv(job_applications(:b_app))           # company B
  end

  def assert_denied
    assert_response :redirect
    assert_redirected_to root_path
  end

  def admin_routes(app = @own, opening = @opening)
    interview = app.interviews.create!(scheduled_at: 1.day.from_now, mode: "video")
    note = app.notes.create!(author: users(:hr_a), body: "x")
    [
      [:get,    "/#{@slug}/admin/job_openings"],
      [:get,    "/#{@slug}/admin/job_openings/general"],
      [:get,    "/#{@slug}/admin/job_openings/new"],
      [:post,   "/#{@slug}/admin/job_openings", { job_opening: { title: "X" } }],
      [:get,    "/#{@slug}/admin/job_openings/#{opening.id}"],
      [:get,    "/#{@slug}/admin/job_openings/#{opening.id}/edit"],
      [:patch,  "/#{@slug}/admin/job_openings/#{opening.id}", { job_opening: { title: "Hacked" } }],
      [:delete, "/#{@slug}/admin/job_openings/#{job_openings(:draft_role).id}"],
      [:patch,  "/#{@slug}/admin/job_openings/#{job_openings(:draft_role).id}/publish"],
      [:patch,  "/#{@slug}/admin/job_openings/#{opening.id}/close"],
      [:patch,  "/#{@slug}/admin/job_openings/#{job_openings(:closed_role).id}/reopen"],
      [:post,   "/#{@slug}/admin/job_openings/#{opening.id}/duplicate"],
      [:get,    "/#{@slug}/admin/job_openings/#{opening.id}/preview"],
      [:patch,  "/#{@slug}/admin/careers_settings", { company: { careers_page_enabled: "0" } }],
      [:get,    "/#{@slug}/admin/candidates"],
      [:get,    "/#{@slug}/admin/candidates/new"],
      [:post,   "/#{@slug}/admin/candidates", { candidate: { first_name: "A", last_name: "B", email: "x@example.test", consent: "1" } }],
      [:get,    "/#{@slug}/admin/candidates/check_email", { email: "ada@example.test" }],
      [:get,    "/#{@slug}/admin/candidates/#{app.candidate_id}"],
      [:get,    "/#{@slug}/admin/candidates/#{app.candidate_id}/edit"],
      [:patch,  "/#{@slug}/admin/candidates/#{app.candidate_id}", { candidate: { first_name: "Z" } }],
      [:delete, "/#{@slug}/admin/candidates/#{app.candidate_id}"],
      [:get,    "/#{@slug}/admin/job_applications"],
      [:get,    "/#{@slug}/admin/job_applications.csv"],
      [:get,    "/#{@slug}/admin/job_applications/#{app.id}"],
      [:patch,  "/#{@slug}/admin/job_applications/#{app.id}", { job_application: { source_detail: "x" } }],
      [:patch,  "/#{@slug}/admin/job_applications/#{app.id}/move_stage", { stage: "offer" }],
      [:patch,  "/#{@slug}/admin/job_applications/#{app.id}/rate", { rating: 1 }],
      [:get,    "/#{@slug}/admin/job_applications/#{app.id}/cv"],
      [:get,    "/#{@slug}/admin/job_applications/#{app.id}/convert_to_employee"],
      [:post,   "/#{@slug}/admin/job_applications/#{app.id}/application_notes", { application_note: { body: "x" } }],
      [:delete, "/#{@slug}/admin/job_applications/#{app.id}/application_notes/#{note.id}"],
      [:post,   "/#{@slug}/admin/job_applications/#{app.id}/interviews", { interview: { scheduled_at: 1.day.from_now.iso8601 } }],
      [:patch,  "/#{@slug}/admin/job_applications/#{app.id}/interviews/#{interview.id}", { interview: { feedback: "x" } }],
      [:delete, "/#{@slug}/admin/job_applications/#{app.id}/interviews/#{interview.id}"]
    ]
  end

  def manager_routes(app = @own)
    interview = app.interviews.create!(scheduled_at: 1.day.from_now, mode: "video", interviewer: users(:manager_a))
    [
      [:get,   "/#{@slug}/manager/job_applications"],
      [:get,   "/#{@slug}/manager/job_applications/#{app.id}"],
      [:get,   "/#{@slug}/manager/job_applications/#{app.id}/cv"],
      [:post,  "/#{@slug}/manager/job_applications/#{app.id}/application_notes", { application_note: { body: "x" } }],
      [:patch, "/#{@slug}/manager/job_applications/#{app.id}/interviews/#{interview.id}", { interview: { feedback: "x" } }]
    ]
  end

  # ── Employees ──────────────────────────────────────────────────

  test "an employee is denied on every admin and manager recruitment route" do
    sign_in users(:emp_a1)
    (admin_routes + manager_routes).each do |verb, path, params|
      send(verb, path, params: params || {})
      assert_denied
    end
    assert_equal "Junior designer", @opening.reload.title
    assert_equal "shortlisted", @own.reload.stage
    assert @own.candidate.reload.deleted_at.nil?
  end

  test "an employee sees no trace of recruitment in the sidebar or dashboard" do
    sign_in users(:emp_a1)
    get "/#{@slug}/employee/dashboard"
    assert_response :success
    assert_no_match(/Job openings|Candidates|Add a CV|Recruitment/, response.body)
  end

  # ── Team managers ──────────────────────────────────────────────

  test "a manager is denied on every admin recruitment route" do
    sign_in users(:manager_a)
    admin_routes.each do |verb, path, params|
      send(verb, path, params: params || {})
      assert_denied
    end
    assert_equal "shortlisted", @own.reload.stage
    assert_equal 4, @own.rating
  end

  test "a manager sees their own team's shortlisted candidates and can download the CV" do
    sign_in users(:manager_a)
    get "/#{@slug}/manager/job_applications"
    assert_response :success
    assert_includes response.body, "Ada Okafor"
    assert_not_includes response.body, "Cara Lee"
    assert_not_includes response.body, "Ben Stone"

    get "/#{@slug}/manager/job_applications/#{@own.id}"
    assert_response :success
    assert_no_match(/Save stage|HR rating|Delete candidate|Convert to employee/, response.body)

    get "/#{@slug}/manager/job_applications/#{@own.id}/cv"
    assert_response :success
    assert_equal "application/pdf", response.media_type
    assert_match(/attachment/, response.headers["Content-Disposition"])
  end

  test "a manager can't see another team's, a general, or a 'new' application, or their CVs" do
    sign_in users(:manager_a)
    [@other, @general, @new_app].each do |app|
      get "/#{@slug}/manager/job_applications/#{app.id}"
      assert_redirected_to root_path
      get "/#{@slug}/manager/job_applications/#{app.id}/cv"
      assert_redirected_to root_path
    end
  end

  test "a manager can add notes and feedback on their own interview only" do
    sign_in users(:manager_a)
    mine   = @own.interviews.create!(scheduled_at: 1.day.from_now, mode: "video", interviewer: users(:manager_a))
    theirs = @own.interviews.create!(scheduled_at: 2.days.from_now, mode: "video", interviewer: users(:hr_a))

    post "/#{@slug}/manager/job_applications/#{@own.id}/application_notes", params: { application_note: { body: "Looks good" } }
    assert_equal "Looks good", @own.notes.first.body

    patch "/#{@slug}/manager/job_applications/#{@own.id}/interviews/#{mine.id}",
          params: { interview: { feedback: "Strong", score: 4, recommendation: "proceed" } }
    assert_equal "Strong", mine.reload.feedback

    patch "/#{@slug}/manager/job_applications/#{@own.id}/interviews/#{theirs.id}", params: { interview: { feedback: "Nope" } }
    assert_redirected_to root_path
    assert_nil theirs.reload.feedback

    post "/#{@slug}/manager/job_applications/#{@other.id}/application_notes", params: { application_note: { body: "x" } }
    assert_redirected_to root_path
    assert_empty @other.notes
  end

  # ── Cross-company ─────────────────────────────────────────────

  test "company A's HR can't see company B's candidates, applications or CVs" do
    sign_in users(:hr_a)
    get "/#{@slug}/admin/job_applications/#{@b_app.id}"
    assert_redirected_to root_path
    get "/#{@slug}/admin/job_applications/#{@b_app.id}/cv"
    assert_redirected_to root_path
    patch "/#{@slug}/admin/job_applications/#{@b_app.id}/move_stage", params: { stage: "offer" }
    assert_equal "shortlisted", @b_app.reload.stage
    get "/#{@slug}/admin/candidates/#{@b_app.candidate_id}"
    assert_redirected_to root_path

    get "/#{@slug}/admin/job_applications"
    assert_not_includes response.body, "Bola Ade"

    # Through company B's slug, HR A has no membership at all.
    get "/studio-b/admin/job_applications/#{@b_app.id}/cv"
    assert_redirected_to root_path
  end

  test "check_email doesn't reveal another company's candidates" do
    sign_in users(:hr_a)
    get "/#{@slug}/admin/candidates/check_email", params: { email: "bola@example.test" }
    assert_response :success
    assert_equal({ "exists" => false }, response.parsed_body)

    get "/#{@slug}/admin/candidates/check_email", params: { email: "ADA@example.test" }
    assert_equal true, response.parsed_body["exists"]
    assert_equal "Ada Okafor", response.parsed_body["name"]
  end

  test "company B's HR can't touch company A's openings" do
    sign_in users(:hr_b)
    patch "/studio-b/admin/job_openings/#{@opening.id}", params: { job_opening: { title: "Hacked" } }
    assert_redirected_to root_path
    patch "/studio-b/admin/job_openings/#{@opening.id}/close"
    delete "/studio-b/admin/job_openings/#{job_openings(:draft_role).id}"
    assert_equal "Junior designer", @opening.reload.title
    assert @opening.open?
    assert_nil job_openings(:draft_role).reload.deleted_at

    patch "/#{@slug}/admin/job_openings/#{@opening.id}/close"
    assert_redirected_to root_path
    assert @opening.reload.open?
  end

  # ── CVs ───────────────────────────────────────────────────────

  test "a signed-out request for a CV is redirected to sign in" do
    get "/#{@slug}/admin/job_applications/#{@own.id}/cv"
    assert_redirected_to new_user_session_path
    get "/#{@slug}/manager/job_applications/#{@own.id}/cv"
    assert_redirected_to new_user_session_path
  end

  test "HR can stream the CV inline (PDF) and as a download, with no storage URL in the page" do
    sign_in users(:hr_a)
    get "/#{@slug}/admin/job_applications/#{@own.id}/cv", params: { disposition: "inline" }
    assert_response :success
    assert_match(/\Ainline/, response.headers["Content-Disposition"])
    assert_equal "private, no-store", response.headers["Cache-Control"]

    get "/#{@slug}/admin/job_applications/#{@own.id}"
    assert_response :success
    assert_no_match(%r{/rails/active_storage|cloudinary}, response.body)
  end

  test "on a role at several studios a manager sees only applications to their own studio" do
    opening = job_openings(:prod_designer)
    opening.update!(all_teams: true)
    @own.reload.update!(team: teams(:design))
    sign_in users(:manager_a)
    get "/#{@slug}/manager/job_applications/#{@own.id}"
    assert_redirected_to root_path

    @own.update!(team: teams(:production))
    get "/#{@slug}/manager/job_applications/#{@own.id}"
    assert_response :success
  end

  test "a CV that storage returns empty is refused, not sent as a 0-byte file" do
    sign_in users(:hr_a)
    blob = @own.cv.blob
    File.write(blob.service.path_for(blob.key), "") # storage hands back nothing
    get "/#{@slug}/admin/job_applications/#{@own.id}/cv", headers: { "HTTP_REFERER" => "/#{@slug}/admin/job_applications/#{@own.id}" }
    assert_redirected_to "/#{@slug}/admin/job_applications/#{@own.id}"
    assert_match(/couldn't fetch this file/, flash[:alert])

    get "/#{@slug}/admin/job_applications/#{@own.id}/cv", params: { disposition: "inline" }
    assert_response :bad_gateway
  end
end
