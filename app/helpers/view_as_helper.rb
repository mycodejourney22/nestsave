module ViewAsHelper
  VIEW_AS_LABELS = {
    "super_admin"  => "Super admin",
    "hr_admin"     => "HR admin",
    "team_manager" => "Team manager",
    "employee"     => "Employee"
  }.freeze

  def view_as_role_label(role)
    VIEW_AS_LABELS.fetch(role.to_s, role.to_s.humanize)
  end

  # "Team manager (Design)" while previewing a manager, else just the role.
  def view_as_banner_label(membership)
    label = view_as_role_label(membership.role)
    membership.team_manager? && membership.team ? "#{label} (#{membership.team.name})" : label
  end
end
