require "test_helper"
require "recruitment_test_helper"
require "rake"

class Recruitment::PurgeExpiredCandidatesServiceTest < ActiveSupport::TestCase
  include RecruitmentTestHelper

  test "removes only expired candidates with no active or hired application, and purges their CVs" do
    # Cara: expired, closed as unsuccessful → purged.
    cara = candidates(:cara)
    cara_app = attach_cv(job_applications(:cara_design))
    cara_app.update!(stage: "unsuccessful", rejection_reason: "other")
    cara.update!(retain_until: 1.day.ago.to_date)

    # Ben: expired but still active → kept.
    candidates(:ben).update!(retain_until: 1.day.ago.to_date)

    # Ada: expired, hired on one application, closed on another → kept.
    ada = candidates(:ada)
    job_applications(:ada_prod).update!(stage: "hired")
    job_applications(:ada_general).update!(stage: "withdrawn")
    ada.update!(retain_until: 1.day.ago.to_date)

    # Bola (company B): not expired → kept.
    result = Recruitment::PurgeExpiredCandidatesService.call
    assert_equal 1, result.value

    assert cara.reload.deleted_at.present?
    assert cara_app.reload.deleted_at.present?
    assert_nil candidates(:ben).reload.deleted_at
    assert_nil ada.reload.deleted_at
    assert_nil candidates(:b_cand).reload.deleted_at
  end

  test "the rake task runs the service" do
    load Rails.root.join("lib/tasks/recruitment.rake") unless Rake::Task.task_defined?("recruitment:purge_expired")
    assert_output(/Purged 0 expired candidate/) { Rake::Task["recruitment:purge_expired"].execute }
  end
end
