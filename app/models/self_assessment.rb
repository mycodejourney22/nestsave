# An employee's own year-end self-assessment (sections 1, 2, 3 and 5).
#
# Visibility:
#   the employee            - their own, every section
#   their team manager      - sections 1, 2 and 5 once submitted (never section 3)
#   hr_admin / super_admin  - every section
#
# Section 4 (the company) is NOT stored here: it's anonymous and goes to
# company_feedback_responses on submit. company_feedback_submitted only records
# that it was sent, so it can't be sent twice.
class SelfAssessment < ApplicationRecord
  belongs_to :review_cycle
  belongs_to :company
  belongs_to :employee_profile
  belongs_to :reopener,           class_name: "User", foreign_key: :reopened_by, optional: true
  belongs_to :shout_out_employee, class_name: "EmployeeProfile", foreign_key: :shout_out_employee_profile_id, optional: true

  has_many :scores, class_name: "SelfAssessmentScore", dependent: :destroy

  STATUSES = %w[not_started draft submitted].freeze
  STATUS_LABELS = { "not_started" => "Not started", "draft" => "In progress", "submitted" => "Submitted" }.freeze
  STATUS_BADGES = {
    "not_started" => "bg-gray-100 text-gray-600", "draft" => "bg-amber-50 text-amber-700",
    "submitted"   => "bg-primary-50 text-primary-700"
  }.freeze

  TEXT_FIELDS   = Questions::PERSONAL.select { |_, q| q[:type] == :text }.keys.freeze
  RATING_FIELDS = Questions::PERSONAL.select { |_, q| q[:type] == :rating }.keys.freeze
  CHOICE_FIELDS = Questions::PERSONAL.select { |_, q| q[:type] == :choice }.keys.freeze
  PERSONAL_FIELDS = Questions::PERSONAL.keys.freeze
  # Fields the employee may change once a submitted assessment is reopened or locked.
  LIFECYCLE_FIELDS = %w[status submitted_at reopened_at reopened_by reopen_note
                        company_feedback_submitted overall_self_score updated_at].freeze

  enum :status, STATUSES.index_with(&:itself)

  validates :status, inclusion: { in: STATUSES }
  validates :employee_profile_id, uniqueness: { scope: :review_cycle_id }
  RATING_FIELDS.each do |f|
    validates f, numericality: { only_integer: true, in: 1..5 }, allow_nil: true
  end
  CHOICE_FIELDS.each do |f|
    validates f, inclusion: { in: Questions::CHOICES[f].keys }, allow_nil: true
  end
  validate :company_matches_cycle
  validate :shout_out_is_a_colleague
  validate :submitted_is_read_only, on: :update

  # Run with `valid?(:submit)` / `save!(context: :submit)`.
  validate :complete_for_submission, on: :submit

  scope :pending,       -> { where(status: %w[not_started draft]) }
  scope :chronological, -> { joins(:review_cycle).order("review_cycles.period_end ASC") }

  delegate :full_name, to: :employee_profile, allow_nil: true

  def editable?
    (not_started? || draft?) && review_cycle.open?
  end

  def due_on
    review_cycle.self_assessment_due_on
  end

  def status_label = STATUS_LABELS[status]
  def status_badge = STATUS_BADGES[status]

  def score_for(criterion)
    scores_by_criterion[criterion.to_s]
  end

  def scores_by_criterion
    scores.each_with_object({}) { |s, h| h[s.criterion] = s.score }
  end

  def comments_by_criterion
    scores.each_with_object({}) { |s, h| h[s.criterion] = s.comment }
  end

  def recalculate_overall_self_score!
    values = scores.reload.map(&:score)
    self.overall_self_score = values.any? ? (values.sum.to_d / values.size).round(2) : nil
  end

  # The same employee's submitted self-assessment in the most recent earlier cycle.
  def previous_self_assessment
    @previous_self_assessment ||= SelfAssessment.kept.submitted
      .where(company_id: company_id, employee_profile_id: employee_profile_id)
      .where.not(id: id)
      .joins(:review_cycle)
      .where(review_cycles: { deleted_at: nil })
      .where("review_cycles.period_end < ?", review_cycle.period_end)
      .order("review_cycles.period_end DESC")
      .first
  end

  # Last year's goals, when there are any to look back on (decision: only then
  # is previous_goals_outcome required).
  def previous_goals
    previous_self_assessment&.goals.presence
  end

  # What's still needed before submitting, as human-readable labels.
  def missing_for_submission
    missing = []
    given = scores_by_criterion
    PerformanceReview::CRITERIA.each do |c|
      missing << "Self-score: #{c[:label]}" unless given[c[:key]].to_i.between?(1, 5)
    end
    Questions::SUBMIT_REQUIRED.each do |f|
      missing << Questions.label(f) if self[f].blank?
    end
    missing << "Did you achieve last year's goals?" if previous_goals && previous_goals_outcome.blank?
    missing
  end

  private

  def company_matches_cycle
    return unless review_cycle && company_id
    errors.add(:company, "must match the review cycle") if review_cycle.company_id != company_id
  end

  def shout_out_is_a_colleague
    return if shout_out_employee_profile_id.blank?
    if shout_out_employee_profile_id == employee_profile_id
      errors.add(:shout_out_employee_profile_id, "can't be yourself")
      return
    end
    colleague = EmployeeProfile.kept.joins(:company_membership)
                               .where(company_memberships: { company_id: company_id })
                               .where(id: shout_out_employee_profile_id)
    errors.add(:shout_out_employee_profile_id, "must be a colleague in your company") unless colleague.exists?
  end

  def submitted_is_read_only
    return unless status_in_database == "submitted"
    return if (changed - LIFECYCLE_FIELDS).empty?
    errors.add(:base, "Submitted self-assessments are read-only")
  end

  def complete_for_submission
    missing = missing_for_submission
    errors.add(:base, "Please complete: #{missing.join('; ')}") if missing.any?
  end
end
