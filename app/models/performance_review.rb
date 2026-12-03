# Confidential: visible to HR and the reviewing team manager only.
# Never expose any of this to the employee namespace.
class PerformanceReview < ApplicationRecord
  belongs_to :review_cycle
  belongs_to :company
  belongs_to :employee_profile
  belongs_to :reviewer,       class_name: "User", optional: true
  belongs_to :signer,         class_name: "User", foreign_key: :signed_off_by, optional: true

  has_many :scores, class_name: "PerformanceReviewScore", dependent: :destroy

  CRITERIA = [
    { key: "quality",         label: "Quality of work",          hint: "Accuracy, finish, client satisfaction" },
    { key: "productivity",    label: "Productivity & deadlines", hint: "Delivers on time, manages workload" },
    { key: "reliability",     label: "Reliability & attendance", hint: "Punctual, dependable, few absences" },
    { key: "teamwork",        label: "Teamwork & communication", hint: "Shares work, keeps others informed" },
    { key: "client_handling", label: "Client handling",          hint: "On shoots and in follow-ups" },
    { key: "initiative",      label: "Initiative & learning",    hint: "Picks up new skills, suggests ideas" }
  ].freeze
  CRITERION_KEYS = CRITERIA.map { |c| c[:key] }.freeze

  RECOMMENDATIONS = {
    "retain"           => { label: "Retain",            hint: "Keep as is",          badge: "bg-gray-100 text-gray-700" },
    "train"            => { label: "Train",             hint: "Name the skill",      badge: "bg-blue-50 text-blue-700" },
    "promote"          => { label: "Promote / raise",   hint: "Ready for more",      badge: "bg-primary-50 text-primary-700" },
    "performance_plan" => { label: "Performance plan",  hint: "Formal targets",      badge: "bg-amber-50 text-amber-700" },
    "exit_process"     => { label: "Exit process",      hint: "Starts HR process",   badge: "bg-red-50 text-red-700" }
  }.freeze

  STATUSES = %w[not_started draft submitted signed_off].freeze
  STATUS_LABELS = {
    "not_started" => "Not started", "draft" => "Draft",
    "submitted"   => "Submitted",   "signed_off" => "Signed off"
  }.freeze
  STATUS_BADGES = {
    "not_started" => "bg-gray-100 text-gray-600", "draft" => "bg-amber-50 text-amber-700",
    "submitted"   => "bg-blue-50 text-blue-700",  "signed_off" => "bg-primary-50 text-primary-700"
  }.freeze

  # Roles whose reviews are written by HR rather than a team manager.
  HR_REVIEWED_ROLES = %w[team_manager hr_admin super_admin].freeze

  enum :status, STATUSES.index_with(&:itself)
  enum :recommendation, RECOMMENDATIONS.keys.index_with(&:itself), prefix: :recommend

  validates :status, inclusion: { in: STATUSES }
  validates :employee_profile_id, uniqueness: { scope: :review_cycle_id }
  validate  :company_matches_cycle
  validate  :signed_off_is_read_only, on: :update

  # Run with `valid?(:submit)` / `save(context: :submit)`.
  validate :complete_for_submission, on: :submit

  scope :pending,       -> { where(status: %w[not_started draft]) }
  scope :completed,     -> { where(status: %w[submitted signed_off]) }
  scope :chronological, -> { joins(:review_cycle).order("review_cycles.period_end ASC") }

  delegate :full_name, to: :employee_profile, allow_nil: true

  def employee_role
    employee_profile&.company_membership&.role
  end

  # :team_manager when the employee's team manager writes it, :hr otherwise.
  def reviewer_role
    HR_REVIEWED_ROLES.include?(employee_role) ? :hr : :team_manager
  end

  def editable?
    (not_started? || draft?) && review_cycle.open?
  end

  def score_for(criterion)
    loaded = scores.loaded? ? scores.detect { |s| s.criterion == criterion.to_s } : scores.find_by(criterion: criterion.to_s)
    loaded&.score
  end

  def scores_by_criterion
    scores.each_with_object({}) { |s, h| h[s.criterion] = s.score }
  end

  def recalculate_overall_score!
    values = scores.reload.map(&:score)
    self.overall_score = values.any? ? (values.sum.to_d / values.size).round(2) : nil
  end

  def recommendation_label
    RECOMMENDATIONS.dig(recommendation, :label)
  end

  def recommendation_badge
    RECOMMENDATIONS.dig(recommendation, :badge)
  end

  def status_label = STATUS_LABELS[status]
  def status_badge = STATUS_BADGES[status]

  # The same employee's review in the most recent earlier cycle.
  def previous_review
    PerformanceReview.kept
      .where(company_id: company_id, employee_profile_id: employee_profile_id)
      .where.not(id: id)
      .joins(:review_cycle)
      .where(review_cycles: { deleted_at: nil })
      .where("review_cycles.period_end < ?", review_cycle.period_end)
      .order("review_cycles.period_end DESC")
      .first
  end

  private

  def company_matches_cycle
    return unless review_cycle && company_id
    errors.add(:company, "must match the review cycle") if review_cycle.company_id != company_id
  end

  def signed_off_is_read_only
    return unless status_in_database == "signed_off"
    changed_fields = changed - %w[follow_up updated_at]
    errors.add(:base, "Signed-off reviews are read-only") if changed_fields.any?
  end

  def complete_for_submission
    given = scores_by_criterion
    missing = CRITERIA.reject { |c| given[c[:key]].to_i.between?(1, 5) }
    if missing.any?
      errors.add(:base, "Score every area before submitting (missing: #{missing.map { |c| c[:label] }.join(', ')})")
    end
    errors.add(:strengths,      "can't be blank") if strengths.blank?
    errors.add(:weaknesses,     "can't be blank") if weaknesses.blank?
    errors.add(:recommendation, "can't be blank") if recommendation.blank?
    errors.add(:justification,  "can't be blank") if justification.blank?
    if recommend_train? && training_needed.blank?
      errors.add(:training_needed, "can't be blank when recommending training")
    end
  end
end
