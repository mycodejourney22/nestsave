module CheckInTestHelper
  JAN = Date.new(2027, 1, 1)

  NOTES = { going_well: "Shared wins text", blockers: "Shared blockers text", feedback_given: "Shared feedback text",
            recognition_given: "Shared recognition text", agreed_actions: "Shared actions text",
            private_note: "Secret private text" }.freeze
  SHARED_TEXT = /Shared (wins|blockers|feedback|recognition|actions) text/
  SECRET      = "Secret private text"

  def open_month!(month = JAN, company: companies(:studio_a))
    CheckIns::OpenMonthService.call(month: month, company: company).value
  end

  def check_in_for(key, month = JAN)
    CheckIn.kept.find_by!(report_membership: company_memberships(key), month: month)
  end

  def log_params(**attrs) = { held_on: Date.current.to_s, format: "video", **NOTES, **attrs }

  def log!(check_in, user, **attrs)
    result = CheckIns::LogService.call(check_in: check_in, user: user, params: log_params(**attrs))
    assert result.success?, result.error
    check_in.reload
  end

  def confirm!(check_in, user)
    result = CheckIns::ConfirmService.call(check_in: check_in, user: user)
    assert result.success?, result.error
    check_in.reload
  end

  def check_in_titles(user)
    Notification.where(user: user, category: "check_in").order(:created_at).pluck(:title)
  end
end
