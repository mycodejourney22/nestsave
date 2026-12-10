# One row per automatic reminder sent, so the daily job is idempotent.
class ProbationReminder < ApplicationRecord
  KINDS = %w[window_open due_today review_overdue decision_due decision_overdue].freeze

  belongs_to :company
  belongs_to :probation
  belongs_to :probation_review, optional: true

  validates :kind, inclusion: { in: KINDS }
  validates :sent_on, presence: true
end
