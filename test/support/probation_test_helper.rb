# Shared helpers for probation tests.
module ProbationTestHelper
  RATINGS = { "quality" => "4", "reliability" => "3", "attitude" => "4", "learning" => "4", "conduct" => "5" }.freeze

  def start_probation!(profile_key, starts_on:, user: users(:hr_a))
    result = Probations::StartService.call(profile: employee_profiles(profile_key), user: user, starts_on: starts_on)
    assert result.success?, result.error
    result.value
  end

  def complete_review_params(final: false, **overrides)
    params = { ratings: RATINGS, progress: "on_track", going_well: "Fast on set-ups" }
    params.merge!(recommendation: "confirm", justification: "Reliable and improving") if final
    params.merge(overrides)
  end

  def submit_review!(review, user:, **overrides)
    saved = Probations::SaveDraftService.call(review: review, user: user,
                                              params: complete_review_params(final: review.final?, **overrides))
    assert saved.success?, saved.error
    result = Probations::SubmitService.call(review: review, user: user)
    assert result.success?, result.error
    review.reload
  end

  def employee_user_ids
    CompanyMembership.where(role: "employee").pluck(:user_id).compact
  end

  # No in-app notification and no email ever reaches an employee-role user.
  def assert_no_employee_notifications
    ids    = employee_user_ids
    emails = User.where(id: ids).pluck(:email)
    assert_equal 0, Notification.where(user_id: ids).count, "An employee got an in-app probation notification"
    perform_enqueued_jobs
    recipients = ActionMailer::Base.deliveries.flat_map(&:to)
    assert (recipients & emails).empty?, "An employee received a probation email: #{recipients & emails}"
  end
end
