require "test_helper"
require "recruitment_test_helper"

class CareersPublicTest < ActionDispatch::IntegrationTest
  include RecruitmentTestHelper
  include ActionMailer::TestHelper

  setup do
    Rack::Attack.reset!
    @company = companies(:studio_a)
    @slug    = @company.slug
    @opening = job_openings(:prod_designer)
  end

  # ── Visibility ────────────────────────────────────────────────

  test "careers page lists only publicly open roles, with the full description on the apply page" do
    get "/#{@slug}/careers"
    assert_response :success
    assert_includes response.body, "Work with us"
    assert_includes response.body, "Junior designer"
    assert_includes response.body, "Video editor"
    assert_not_includes response.body, "Draft role"
    assert_not_includes response.body, "Closed role"
    assert_not_includes response.body, "Expired role"
    assert_includes response.body, "Hiring powered by NestSave"
    assert_match(/<title>Careers at Studio A<\/title>/, response.body)

    get "/#{@slug}/careers/junior-designer/apply"
    assert_response :success
    assert_includes response.body, "About the role."
    assert_select "ul li", text: "Do things"
  end

  test "404 when the careers page is off" do
    @company.update!(careers_page_enabled: false)
    get "/#{@slug}/careers"
    assert_response :not_found
    get "/#{@slug}/careers/junior-designer/apply"
    assert_response :not_found
    post "/#{@slug}/careers/junior-designer/apply", params: apply_params
    assert_response :not_found
    assert_nil Candidate.find_by_email(@company, "tolu@example.test")

    get "/studio-b/careers"
    assert_response :not_found
  end

  test "404 for draft, closed, expired, unknown and other-company openings" do
    %w[draft-role closed-role expired-role nope b-role].each do |slug|
      get "/#{@slug}/careers/#{slug}"
      assert_response :not_found, slug
      get "/#{@slug}/careers/#{slug}/apply"
      assert_response :not_found, slug
      post "/#{@slug}/careers/#{slug}/apply", params: apply_params
      assert_response :not_found, slug
    end
    get "/no-such-company/careers"
    assert_response :not_found
  end

  test "salary shows publicly only when salary_visible" do
    get "/#{@slug}/careers"
    assert_includes response.body, "£24,000 – £28,000 a year"
    @opening.update!(salary_visible: false)
    get "/#{@slug}/careers"
    assert_not_includes response.body, "£24,000"
    get "/#{@slug}/careers/junior-designer"
    assert_not_includes response.body, "£24,000"
  end

  # ── Submitting ────────────────────────────────────────────────

  test "a valid submission creates candidate and application, records consent, emails and notifies HR" do
    assert_difference -> { Candidate.count } => 1, -> { JobApplication.count } => 1, -> { Notification.count } => 2 do
      assert_enqueued_emails 1 do
        post "/#{@slug}/careers/junior-designer/apply", params: apply_params
      end
    end
    assert_redirected_to "/#{@slug}/careers/thanks"
    follow_redirect!
    assert_includes response.body, "Thanks, Tolu."
    assert_includes response.body, "Junior designer"

    candidate = Candidate.find_by_email(@company, "tolu@example.test")
    assert candidate.consent_given_at.present?
    assert_equal Date.current + 6.months, candidate.retain_until
    app = candidate.job_applications.first
    assert_equal @opening, app.job_opening
    assert_equal "careers_page", app.source
    assert_equal "new", app.stage
    assert_equal "application/pdf", app.cv.blob.content_type
    assert_equal 1, app.stage_changes.count
    assert_equal %w[hr_a admin_a].map { |u| users(u).id }.sort,
                 Notification.where(title: "New application: Tolu Adeyemi for Junior designer (Production)").pluck(:user_id).sort
  end

  test "a general application has no opening" do
    post "/#{@slug}/careers/apply", params: apply_params(email: "gen@example.test", cv: docx_upload)
    assert_redirected_to "/#{@slug}/careers/thanks"
    app = Candidate.find_by_email(@company, "gen@example.test").job_applications.first
    assert_nil app.job_opening
    assert_equal "application/vnd.openxmlformats-officedocument.wordprocessingml.document", app.cv.blob.content_type
  end

  test "rejected without consent, without a CV, with a disguised file or one over 10 MB" do
    [
      apply_params(consent: "0"),
      apply_params(cv: nil),
      apply_params(cv: Rack::Test::UploadedFile.new(file_fixture("renamed_exe.pdf"), "application/pdf")),
      apply_params(cv: big_pdf_upload)
    ].each do |params|
      assert_no_difference -> { JobApplication.count } do
        post "/#{@slug}/careers/junior-designer/apply", params: params
      end
      assert_response :unprocessable_entity
      assert_select "[role=alert]"
      assert_select "input[name='application[first_name]'][value='Tolu']"
    end
    assert_nil Candidate.find_by_email(@company, "tolu@example.test")
  end

  test "a required cover letter is checked on the server" do
    @opening.update!(cover_letter_mode: "required")
    post "/#{@slug}/careers/junior-designer/apply", params: apply_params(cover_letter: "")
    assert_response :unprocessable_entity
    assert_includes response.body, "Please add a cover letter."
  end

  test "a filled honeypot creates nothing" do
    assert_no_difference -> { Candidate.count } do
      assert_no_enqueued_emails do
        post "/#{@slug}/careers/junior-designer/apply", params: apply_params.merge(company_website: "http://spam.test")
      end
    end
    assert_redirected_to "/#{@slug}/careers/thanks"
  end

  test "applying twice reuses the candidate; twice to the same opening keeps one application" do
    post "/#{@slug}/careers/junior-designer/apply", params: apply_params
    Rack::Attack.reset!
    assert_no_difference -> { Candidate.count } do
      assert_no_difference -> { JobApplication.count } do
        post "/#{@slug}/careers/junior-designer/apply", params: apply_params(email: "TOLU@example.test", cv: docx_upload)
      end
    end
    candidate = Candidate.find_by_email(@company, "tolu@example.test")
    app = candidate.job_applications.sole
    assert_equal "cv.docx", app.cv.filename.to_s
    assert_match(/Applied again/, app.notes.first.body)

    Rack::Attack.reset!
    assert_difference -> { JobApplication.count } => 1, -> { Candidate.count } => 0 do
      post "/#{@slug}/careers/video-editor/apply", params: apply_params
    end
  end

  test "the public form can't overwrite an existing candidate's name" do
    post "/#{@slug}/careers/video-editor/apply",
         params: apply_params(email: "ada@example.test", first_name: "Mallory", last_name: "X")
    assert_equal "Ada", candidates(:ada).reload.first_name
  end

  test "applications are throttled per IP" do
    6.times { post "/#{@slug}/careers/junior-designer/apply", params: apply_params(consent: "0") }
    assert_response :too_many_requests
  end

  test "thanks and privacy pages render; privacy names the retention period" do
    get "/#{@slug}/careers/privacy"
    assert_response :success
    assert_includes response.body, "6 months"
    get "/#{@slug}/careers/thanks"
    assert_response :success
  end

  test "the confirmation email uses the company's name, not NestSave branding" do
    post "/#{@slug}/careers/junior-designer/apply", params: apply_params
    perform_enqueued_jobs
    mail = ActionMailer::Base.deliveries.last
    assert_equal ["tolu@example.test"], mail.to
    assert_includes mail.html_part.body.to_s, "Thanks for applying for Junior designer (Production) at Studio A"
    assert_not_includes mail.html_part.body.to_s, "NestSave"
    assert_not_includes mail.text_part.body.to_s, "NestSave"
  end

  # ── Studios ───────────────────────────────────────────────────

  test "a role at one studio needs no choice and the application gets that studio" do
    get "/#{@slug}/careers/junior-designer/apply"
    assert_select "input[name='application[team_id]']", count: 0

    post "/#{@slug}/careers/junior-designer/apply", params: apply_params
    assert_redirected_to "/#{@slug}/careers/thanks"
    assert_equal teams(:production), Candidate.find_by_email(@company, "tolu@example.test").job_applications.sole.team
  end

  test "a role at several studios asks which one, and keeps the choice" do
    @opening.update!(studio_ids: [teams(:production).id, teams(:design).id])
    get "/#{@slug}/careers"
    assert_includes response.body, "Design, Production"

    get "/#{@slug}/careers/junior-designer/apply"
    assert_select "input[type=radio][name='application[team_id]']", count: 2

    assert_no_difference "JobApplication.count" do
      post "/#{@slug}/careers/junior-designer/apply", params: apply_params
    end
    assert_response :unprocessable_entity
    assert_includes response.body, "Please choose the studio you&#39;re applying to."

    post "/#{@slug}/careers/junior-designer/apply", params: apply_params(team_id: teams(:design).id)
    assert_redirected_to "/#{@slug}/careers/thanks"
    assert_equal teams(:design), Candidate.find_by_email(@company, "tolu@example.test").job_applications.sole.team
  end

  test "a studio the role isn't offered at, or another company's team, is refused" do
    @opening.update!(studio_ids: [teams(:production).id, teams(:design).id])
    other = @company.teams.create!(name: "Not hiring")
    [other.id, teams(:b_team).id].each do |team_id|
      assert_no_difference "JobApplication.count" do
        post "/#{@slug}/careers/junior-designer/apply", params: apply_params(team_id: team_id)
      end
      assert_response :unprocessable_entity
    end
  end

  test "an all-studios role offers every active studio, including new ones" do
    @opening.update!(all_teams: true)
    added = @company.teams.create!(name: "Lekki")
    @company.teams.create!(name: "Closed studio", active: false)
    get "/#{@slug}/careers/junior-designer/apply"
    assert_select "input[type=radio][name='application[team_id]']", count: 3
    assert_includes response.body, "All studios"

    post "/#{@slug}/careers/junior-designer/apply", params: apply_params(team_id: added.id)
    assert_redirected_to "/#{@slug}/careers/thanks"
  end
end
