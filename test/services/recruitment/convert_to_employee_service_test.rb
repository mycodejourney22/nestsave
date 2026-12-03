require "test_helper"
require "recruitment_test_helper"

class Recruitment::ConvertToEmployeeServiceTest < ActiveSupport::TestCase
  include RecruitmentTestHelper

  setup do
    @app     = attach_cv(job_applications(:ada_prod))
    @profile = employee_profiles(:emp_a1)
    @user    = users(:hr_a)
  end

  test "only works for hired applications" do
    assert Recruitment::ConvertToEmployeeService.prefill(application: @app).failure?
    assert Recruitment::ConvertToEmployeeService.call(application: @app, profile: @profile, user: @user).failure?
    assert_nil @app.reload.employee_profile_id
  end

  test "prefill takes name, email, job title, team and employment type from the application" do
    @app.update!(stage: "hired")
    values = Recruitment::ConvertToEmployeeService.prefill(application: @app).value
    assert_equal "Ada Okafor", values[:full_name]
    assert_equal "ada@example.test", values[:email]
    assert_equal "Junior designer", values[:job_title]
    assert_equal teams(:production).id, values[:team_id]
    assert_equal "full_time", values[:employment_type]
  end

  test "links the profile and copies the CV into a new blob" do
    @app.update!(stage: "hired")
    assert_difference -> { @profile.documents.count } => 1 do
      assert Recruitment::ConvertToEmployeeService.call(application: @app, profile: @profile, user: @user).success?
    end
    assert_equal @profile, @app.reload.employee_profile
    doc = @profile.documents.last
    assert_equal ["CV", "other"], [doc.title, doc.category]
    assert_equal @app.cv.blob.checksum, doc.file.blob.checksum
    assert_not_equal @app.cv.blob.id, doc.file.blob.id

    assert Recruitment::ConvertToEmployeeService.call(application: @app, profile: @profile, user: @user).failure?, "only once"
  end

  test "refuses a profile from another company" do
    @app.update!(stage: "hired")
    result = Recruitment::ConvertToEmployeeService.call(application: @app, profile: employee_profiles(:emp_b), user: @user)
    assert result.failure?
  end
end
