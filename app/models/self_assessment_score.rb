class SelfAssessmentScore < ApplicationRecord
  belongs_to :self_assessment

  # Same six criteria as the manager's review: reuse the constant, never copy it.
  validates :criterion, inclusion: { in: PerformanceReview::CRITERION_KEYS },
                        uniqueness: { scope: :self_assessment_id }
  validates :score, numericality: { only_integer: true, in: 1..5 }
  validate  :assessment_not_submitted

  before_destroy :ensure_assessment_not_submitted

  private

  # Checks the saved status, so scores still validate while the assessment
  # itself is being submitted.
  def assessment_not_submitted
    errors.add(:base, "Submitted self-assessments are read-only") if locked?
  end

  def ensure_assessment_not_submitted
    throw :abort if locked?
  end

  def locked?
    self_assessment&.status_in_database == "submitted"
  end
end
