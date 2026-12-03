class ReviewCycle < ApplicationRecord
  belongs_to :company
  belongs_to :creator, class_name: "User", foreign_key: :created_by, optional: true

  has_many :performance_reviews, -> { kept }, dependent: :destroy
  has_many :hiring_needs, dependent: :destroy

  STATUSES = %w[draft open closed].freeze
  enum :status, { draft: "draft", open: "open", closed: "closed" }

  validates :name, presence: true,
            uniqueness: { scope: :company_id, case_sensitive: false, conditions: -> { where(deleted_at: nil) } }
  validates :period_start, :period_end, :manager_due_on, presence: true
  validates :status, inclusion: { in: STATUSES }
  validate  :period_order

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

  def period_order
    return if period_start.blank? || period_end.blank?
    errors.add(:period_end, "must be after the period start") if period_end < period_start
  end
end
