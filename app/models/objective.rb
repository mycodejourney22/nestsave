# An objective: company-level (set by the super admin) or individual (an HR
# admin's or team manager's own, optionally supporting a company objective).
# Never visible to employees.
class Objective < ApplicationRecord
  LEVELS   = %w[company individual].freeze
  STATUSES = %w[draft active completed cancelled].freeze
  MAX_KEY_RESULTS       = 5
  SOFT_LIMIT_PER_PERSON = 5
  INDIVIDUAL_ROLES      = %w[hr_admin team_manager].freeze

  STATUS_LABELS = { "draft" => "Draft", "active" => "Active", "completed" => "Completed", "cancelled" => "Cancelled" }.freeze
  STATUS_BADGES = {
    "draft"     => "bg-gray-100 text-gray-600",
    "active"    => "bg-blue-50 text-blue-700",
    "completed" => "bg-primary-50 text-primary-700",
    "cancelled" => "bg-gray-100 text-gray-500 line-through"
  }.freeze

  belongs_to :company
  belongs_to :okr_period
  belongs_to :owner_membership, class_name: "CompanyMembership"
  belongs_to :parent_objective, class_name: "Objective", optional: true
  belongs_to :creator, class_name: "User", foreign_key: :created_by, optional: true

  has_many :key_results, -> { kept.order(:position, :created_at) }, dependent: :destroy, inverse_of: :objective
  has_many :supporting_objectives, -> { kept }, class_name: "Objective", foreign_key: :parent_objective_id

  enum :level,  LEVELS.index_with(&:itself)
  enum :status, STATUSES.index_with(&:itself)

  validates :title, presence: true, length: { maximum: 140 }
  validates :level, inclusion: { in: LEVELS }
  validates :status, inclusion: { in: STATUSES }
  validates :progress, numericality: { greater_than_or_equal_to: 0, less_than_or_equal_to: 100 }
  validate  :same_company
  validate  :owner_matches_level
  validate  :parent_is_company_objective_in_same_period

  scope :visible_company, -> { kept.company.where(status: %w[active completed]) }
  scope :ordered,         -> { order(:position, :created_at) }

  # Completed and cancelled objectives, and anything in a closed period, can't change.
  def read_only?
    completed? || cancelled? || okr_period.closed? || deleted?
  end

  def owner_name
    owner_membership&.display_name
  end

  # "Left" / "No longer a manager", for the super admin's view of past owners.
  def owner_status_note
    m = owner_membership
    return nil if m.nil? || company?
    return "Left" if m.left? || m.deleted?
    return "Suspended" if m.suspended?
    return "No longer a manager" unless INDIVIDUAL_ROLES.include?(m.role)
    nil
  end

  def owner_role_label
    case owner_membership&.role
    when "super_admin"  then "Super admin"
    when "hr_admin"     then "HR admin"
    when "team_manager" then [owner_membership.team&.name, "team manager"].compact.join(" ")
    else "Former manager"
    end
  end

  # The company objective this supports was cancelled or deleted. The link is
  # kept so the individual objective keeps working; the page says so.
  def supported_objective_removed?
    individual? && parent_objective.present? && (parent_objective.deleted? || parent_objective.cancelled?)
  end

  # Visible, still-current parent, or nil.
  def supported_objective
    parent_objective unless parent_objective.nil? || supported_objective_removed?
  end

  def recalculate_progress!
    values = key_results.reload.map(&:progress)
    update_column(:progress, values.any? ? (values.sum / values.size).round(2) : 0)
  end

  def status_label = STATUS_LABELS[status]
  def status_badge = STATUS_BADGES[status]

  private

  def same_company
    errors.add(:okr_period, "must belong to the same company") if okr_period && okr_period.company_id != company_id
    errors.add(:owner_membership, "must belong to the same company") if owner_membership && owner_membership.company_id != company_id
  end

  def owner_matches_level
    return unless owner_membership && level && (new_record? || will_save_change_to_owner_membership_id? || will_save_change_to_level?)
    role = owner_membership.role
    if company? && role != "super_admin"
      errors.add(:base, "Only a super admin can own a company objective")
    elsif individual? && !INDIVIDUAL_ROLES.include?(role)
      errors.add(:base, "Only HR admins and team managers can own an individual objective")
    end
  end

  def parent_is_company_objective_in_same_period
    return if parent_objective_id.nil?
    return unless new_record? || will_save_change_to_parent_objective_id? || will_save_change_to_okr_period_id?
    parent = parent_objective
    if company?
      errors.add(:parent_objective, "can only be set on individual objectives")
    elsif parent.nil? || !parent.company? || parent.deleted?
      errors.add(:parent_objective, "must be a company objective")
    elsif parent.company_id != company_id || parent.okr_period_id != okr_period_id
      errors.add(:parent_objective, "must be a company objective in the same period")
    end
  end
end
