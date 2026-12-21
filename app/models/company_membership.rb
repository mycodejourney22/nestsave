class CompanyMembership < ApplicationRecord
  belongs_to :user, optional: true
  belongs_to :company
  belongs_to :inviter, class_name: "User", foreign_key: :invited_by, optional: true
  belongs_to :team, optional: true
  # Optional exception set by HR, for display on the organogram only. It never
  # decides who approves leave or writes reviews. See OrgChart::ManagerResolver.
  belongs_to :reports_to, class_name: "CompanyMembership", optional: true

  has_one  :employee_profile,   dependent: :destroy
  has_many :savings_plans,       -> { kept }, dependent: :destroy
  has_many :salary_advances,     -> { kept }, dependent: :destroy
  has_many :withdrawal_requests, dependent: :destroy
  has_many :transactions,        dependent: :destroy
  # OKRs: kept when someone leaves or is demoted, so the super admin can still see them.
  has_many :owned_objectives,    -> { kept }, class_name: "Objective", foreign_key: :owner_membership_id, dependent: :restrict_with_error

  ROLES    = %w[employee team_manager hr_admin super_admin].freeze
  STATUSES = %w[active suspended left pending].freeze

  enum :role, {
    employee:     "employee",
    team_manager: "team_manager",
    hr_admin:     "hr_admin",
    super_admin:  "super_admin"
  }

  enum :status, { active: "active", suspended: "suspended", left: "left", pending: "pending" }

  validates :role,   inclusion: { in: ROLES }
  validates :status, inclusion: { in: STATUSES }
  validates :user_id, uniqueness: {
    scope: :company_id,
    conditions: -> { where(deleted_at: nil) },
    message: "is already a member of this company"
  }, if: -> { user_id.present? }
  # Only checked when it changes, so a manager can still leave or be suspended.
  validate :reports_to_is_allowed, if: -> { reports_to_id.present? && will_save_change_to_reports_to_id? }

  scope :active,          -> { kept.where(status: "active") }
  scope :hr_admins,       -> { kept.where(role: "hr_admin") }
  scope :team_managers,   -> { kept.where(role: "team_manager") }
  scope :pending_invites, -> { kept.where(status: "pending") }
  scope :cancellable,     -> { kept.where(status: "pending") }

  # Leaving (or a cancelled invite) ends any open probation and its reminders.
  after_update_commit :cancel_open_probation, if: :probation_should_end?
  # So does their open monthly check-in. Their reports' ones move to a new
  # manager in the daily job (CheckIns::ReassignService).
  after_update_commit :cancel_open_check_ins, if: :probation_should_end?

  delegate :current_salary, :job_title, :department, to: :employee_profile, allow_nil: true

  # The membership permission checks should use for this user and company:
  # the request's effective membership (which may be a super admin's "View as"
  # preview) when it matches, otherwise the database lookup (jobs, tests, etc.).
  def self.effective_for(user, company)
    current = Current.membership
    if current && user && company.respond_to?(:id) &&
       current.user_id == user.id && current.company_id == company.id
      return current
    end
    user&.active_membership_for(company)
  end

  def hr_or_above?
    hr_admin? || super_admin?
  end

  def team_manager_or_above?
    team_manager? || hr_admin? || super_admin?
  end

  def can_access_hr?
    hr_or_above?
  end

  def can_access_payroll?
    hr_or_above?
  end

  def can_access_team?
    team_manager_or_above?
  end

  def can_manage_company?
    super_admin?
  end

  def cancellable?
    !deleted? && pending?
  end

  def deactivate!
    update!(status: :suspended)
  end

  def reactivate!
    update!(status: :active)
  end

  def display_name
    user&.full_name || invited_name || "—"
  end

  def display_email
    user&.email || invited_email || "—"
  end

  def display_initials
    display_name.split.first(2).map { |w| w[0].upcase }.join
  end

  def reports_to_is_allowed
    if reports_to_id == id
      errors.add(:base, "#{display_name} can't report to themselves.")
    elsif !CompanyMembership.active.exists?(id: reports_to_id, company_id: company_id)
      errors.add(:base, "Choose someone who is active in this company.")
    elsif OrgChart::Owner.for(company)&.id == id
      errors.add(:base, "#{display_name} is the owner, so they report to nobody.")
    elsif OrgChart::ManagerResolver.loop_if?(membership: self, reports_to_id: reports_to_id)
      errors.add(:base, "#{display_name} can't report to someone who already reports to them, directly or through a team.")
    end
  end

  def probation_should_end?
    (saved_change_to_status? && left?) || (saved_change_to_deleted_at? && deleted?)
  end

  def cancel_open_probation
    Probations::CancelService.call_for_departure(membership: self)
  end

  def cancel_open_check_ins
    CheckIns::CancelService.call_for_departure(membership: self)
  end

  def outstanding_advance_balance
    salary_advances.where(status: %w[approved disbursed repaying]).sum(:amount)
  end

  def has_active_advance?
    salary_advances.where(status: %w[pending approved disbursed repaying]).exists?
  end
end
