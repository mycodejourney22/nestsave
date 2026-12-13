class ReviewCycle < ApplicationRecord
  belongs_to :company
  belongs_to :creator, class_name: "User", foreign_key: :created_by, optional: true

  has_many :performance_reviews, -> { kept }, dependent: :destroy
  has_many :hiring_needs, dependent: :destroy
  has_many :self_assessments, -> { kept }, dependent: :destroy
  # Anonymous: never join these to people.
  has_many :company_feedback_responses, dependent: :destroy

  # Days before the managers' deadline that employees' self-assessments are due,
  # when HR doesn't pick a date.
  SELF_ASSESSMENT_LEAD_DAYS = 7

  STATUSES = %w[draft open closed].freeze
  enum :status, { draft: "draft", open: "open", closed: "closed" }

  validates :name, presence: true,
            uniqueness: { scope: :company_id, case_sensitive: false, conditions: -> { where(deleted_at: nil) } }
  validates :period_start, :period_end, :manager_due_on, presence: true
  validates :status, inclusion: { in: STATUSES }
  validates :self_assessment_due_on, presence: true
  validate  :period_order
  validate  :self_assessment_before_manager_deadline

  before_validation :default_self_assessment_due_on

  scope :recent_first, -> { order(period_end: :desc, created_at: :desc) }

  # The most recent closed cycle in the same company that ended before this one.
  def previous_closed_cycle
    company_cycles.closed.where("period_end < ?", period_end).recent_first.first
  end

  def average_score
    avg = performance_reviews.where(status: %w[submitted signed_off]).average(:overall_score)
    avg&.round(1)
  end

  def status_label
    status.capitalize
  end

  private

  def company_cycles
    ReviewCycle.kept.where(company_id: company_id)
  end

  def default_self_assessment_due_on
    return if self_assessment_due_on.present? || manager_due_on.blank?
    self.self_assessment_due_on = manager_due_on - SELF_ASSESSMENT_LEAD_DAYS
  end

  # Managers should be able to read the self-assessment before writing their review.
  def self_assessment_before_manager_deadline
    return if self_assessment_due_on.blank? || manager_due_on.blank?
    return if self_assessment_due_on < manager_due_on
    errors.add(:self_assessment_due_on, "must be before the managers' deadline")
  end

  def period_order
    return if period_start.blank? || period_end.blank?
    errors.add(:period_end, "must be after the period start") if period_end < period_start
  end
end
