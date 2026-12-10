# Confidential: visible to HR and the reviewing team manager only.
# Never expose any of this to the employee namespace.
class Probation < ApplicationRecord
  DEFAULT_LENGTH_MONTHS      = 3
  MAX_TOTAL_EXTENSION_MONTHS = 3
  EXTENSION_OPTIONS          = [1, 2, 3].freeze
  DECISION_WARNING_DAYS      = 14

  STATUSES      = %w[in_progress extended confirmed not_confirmed cancelled].freeze
  OPEN_STATUSES = %w[in_progress extended].freeze
  STATUS_LABELS = {
    "in_progress" => "In progress", "extended" => "Extended", "confirmed" => "Confirmed",
    "not_confirmed" => "Not confirmed", "cancelled" => "Cancelled"
  }.freeze
  STATUS_BADGES = {
    "in_progress"   => "bg-gray-100 text-gray-700",
    "extended"      => "bg-blue-50 text-blue-700",
    "confirmed"     => "bg-primary-50 text-primary-700",
    "not_confirmed" => "bg-red-50 text-red-700",
    "cancelled"     => "bg-gray-100 text-gray-500"
  }.freeze

  belongs_to :company
  belongs_to :employee_profile
  belongs_to :decider, class_name: "User", foreign_key: :decided_by, optional: true
  belongs_to :creator, class_name: "User", foreign_key: :created_by, optional: true

  has_many :reminders,  class_name: "ProbationReminder", dependent: :delete_all
  has_many :reviews,    -> { kept.order(:month_number) }, class_name: "ProbationReview", dependent: :destroy
  has_many :extensions, -> { order(:created_at) }, class_name: "ProbationExtension", dependent: :delete_all

  enum :status, STATUSES.index_with(&:itself)

  validates :status, inclusion: { in: STATUSES }
  validates :starts_on, :original_ends_on, :ends_on, presence: true
  validate  :company_matches_employee
  validate  :ends_after_start

  scope :open,      -> { kept.where(status: OPEN_STATUSES) }
  scope :completed, -> { kept.where(status: %w[confirmed not_confirmed cancelled]) }

  delegate :full_name, to: :employee_profile, allow_nil: true

  def self.default_ends_on(starts_on)
    starts_on + DEFAULT_LENGTH_MONTHS.months
  end

  def open?
    OPEN_STATUSES.include?(status) && !deleted?
  end

  def membership
    employee_profile.company_membership
  end

  def extended_months
    extensions.sum(&:months)
  end

  def months_left_to_extend
    MAX_TOTAL_EXTENSION_MONTHS - extended_months
  end

  def total_months
    reviews.map(&:month_number).max || DEFAULT_LENGTH_MONTHS
  end

  # The latest review marked final (a submitted final review stays final
  # after an extension, so there can be more than one).
  def final_review
    reviews.select(&:final?).max_by(&:month_number)
  end

  def next_unfinished_review
    reviews.select(&:unfinished?).min_by(&:month_number)
  end

  def days_left(today = Date.current)
    (ends_on - today).to_i
  end

  def decision_due?(today = Date.current)
    open? && ends_on <= today + DECISION_WARNING_DAYS
  end

  def decision_overdue?(today = Date.current)
    open? && ends_on < today
  end

  def days_without_decision(today = Date.current)
    decision_overdue?(today) ? (today - ends_on).to_i : 0
  end

  def overdue_reviews(today = Date.current)
    open? ? reviews.select { |r| r.overdue?(today) } : []
  end

  def unread_reviews
    reviews.select(&:unread_by_hr?)
  end

  def needs_action?(today = Date.current)
    return unread_reviews.any? unless open?
    overdue_reviews(today).any? || unread_reviews.any? || decision_due?(today)
  end

  # The profile's start date was changed after reviews were submitted, so the
  # dates were left alone for HR to sort out.
  def start_date_mismatch?
    open? && employee_profile.employment_start_date.present? &&
      employee_profile.employment_start_date != starts_on
  end

  def status_label = STATUS_LABELS[status]
  def status_badge = STATUS_BADGES[status]

  private

  def company_matches_employee
    return unless employee_profile && company_id
    if employee_profile.company_membership&.company_id != company_id
      errors.add(:company, "must match the employee")
    end
  end

  def ends_after_start
    return unless starts_on && ends_on
    errors.add(:ends_on, "must be after the start date") if ends_on <= starts_on
  end
end
