module CheckInsHelper
  CHECK_IN_BADGES = {
    "due"       => ["Due", "bg-gray-100 text-gray-600"],
    "logged"    => ["Logged · Not confirmed", "bg-blue-50 text-blue-700"],
    "confirmed" => ["Confirmed", "bg-primary-50 text-primary-700"],
    "missed"    => ["Missed", "bg-red-50 text-red-700"],
    "cancelled" => ["Cancelled", "bg-gray-100 text-gray-500 line-through"]
  }.freeze

  CHECK_IN_CELLS = {
    missed: "bg-red-50 text-red-700",
    done:   "bg-primary-50 text-primary-700",
    open:   "bg-amber-50 text-amber-700",
    none:   "text-gray-400"
  }.freeze

  def check_in_badge(check_in)
    label, classes = check_in.disputed? ? ["Disputed", "bg-amber-50 text-amber-700"] : CHECK_IN_BADGES.fetch(check_in.status)
    badge = check_in_pill(label, classes)
    check_in.logged_late? ? safe_join([badge, " ", check_in_pill("Logged late", "bg-gray-100 text-gray-600")]) : badge
  end

  def check_in_pill(label, classes)
    tag.span(label, class: "inline-flex items-center rounded-full px-2 py-0.5 text-xs font-medium #{classes}")
  end

  def check_in_cell_class(cell) = CHECK_IN_CELLS.fetch(cell.state)

  def check_in_date(date) = date.strftime("%-d %b %Y")

  # Sidebar: does this person hold check-ins with anyone?
  def check_ins_team_link?(membership)
    return false unless membership && CheckInPolicy.manager_side?(membership)
    CheckInPolicy.managed_by(membership).exists? ||
      CheckIns::ReportingLines.new(@current_company).report_ids(membership.id).any?
  end

  # Their own check-in for this month, for the employee dashboard.
  def my_check_in_this_month(membership)
    CheckInPolicy.visible_to(membership).where(report_membership_id: membership.id).for_month(Date.current)
                 .where.not(status: "cancelled").includes(:company, manager_membership: :user).first
  end

  def check_ins_to_hold_count(membership)
    return 0 unless @current_company.check_ins_enabled?
    CheckInPolicy.managed_by(membership).due.for_month(Date.current).count
  end
end
