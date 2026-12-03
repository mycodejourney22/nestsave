class PerformanceReviewScore < ApplicationRecord
  belongs_to :performance_review

  validates :criterion, inclusion: { in: PerformanceReview::CRITERION_KEYS },
                        uniqueness: { scope: :performance_review_id }
  validates :score, numericality: { only_integer: true, in: 1..5 }
  validate  :review_not_signed_off

  before_destroy :ensure_review_not_signed_off

  private

  def review_not_signed_off
    errors.add(:base, "Signed-off reviews are read-only") if performance_review&.signed_off?
  end

  def ensure_review_not_signed_off
    throw :abort if performance_review&.signed_off?
  end
end
