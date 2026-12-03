require "test_helper"

class Recruitment::MoveStageServiceTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper

  setup do
    @app  = job_applications(:ada_prod)
    @user = users(:hr_a)
  end

  test "writes a stage-change row and updates stage_changed_at" do
    travel_to 1.hour.from_now do
      result = Recruitment::MoveStageService.call(application: @app, user: @user, to_stage: "interviewing", note: "Booked")
      assert result.success?
      change = @app.stage_changes.first
      assert_equal ["shortlisted", "interviewing", @user.id, "Booked"],
                   [change.from_stage, change.to_stage, change.changed_by, change.note]
      assert_in_delta Time.current, @app.reload.stage_changed_at, 1
    end
  end

  test "any stage can move back (undo)" do
    Recruitment::MoveStageService.call(application: @app, user: @user, to_stage: "offer")
    assert Recruitment::MoveStageService.call(application: @app, user: @user, to_stage: "new").success?
    assert_equal "new", @app.reload.stage
    assert_equal 2, @app.stage_changes.count
  end

  test "unsuccessful needs a reason" do
    result = Recruitment::MoveStageService.call(application: @app, user: @user, to_stage: "unsuccessful")
    assert result.failure?
    assert_equal "shortlisted", @app.reload.stage
    assert_empty @app.stage_changes
  end

  test "sends the unsuccessful email only when asked, and resets retention" do
    assert_no_enqueued_emails do
      Recruitment::MoveStageService.call(application: @app, user: @user, to_stage: "unsuccessful", reason: "role_filled")
    end
    assert_equal "role_filled", @app.reload.rejection_reason
    assert_equal Date.current + 6.months, @app.candidate.reload.retain_until

    Recruitment::MoveStageService.call(application: @app, user: @user, to_stage: "shortlisted")
    assert_nil @app.reload.rejection_reason

    assert_enqueued_email_with RecruitmentMailer, :application_unsuccessful, args: [@app] do
      Recruitment::MoveStageService.call(application: @app, user: @user, to_stage: "unsuccessful",
                                         reason: "skills_mismatch", send_email: "1")
    end
  end

  test "rejects unknown stages and no-op moves" do
    assert Recruitment::MoveStageService.call(application: @app, user: @user, to_stage: "bogus").failure?
    assert Recruitment::MoveStageService.call(application: @app, user: @user, to_stage: "shortlisted").failure?
  end
end
