# Confidential: visible to HR and the reviewing team manager only.
# Never shown to the employee being reviewed.
class ProbationReview < ApplicationRecord
  WINDOW_DAYS = 7 # the review can be written from 7 days before it is due

  CRITERIA = [
    { key: "quality",     label: "Quality of work",          hint: "Accuracy and standard of work" },
    { key: "reliability", label: "Attendance & punctuality", hint: "On time, few unplanned absences" },
    { key: "attitude",    label: "Attitude & teamwork",      hint: "Works well with others, takes feedback" },
    { key: "learning",    label: "Learning the role",        hint: "Picking up skills, processes and tools" },
    { key: "conduct",     label: "Following policies",       hint: "Company rules, safety, client conduct" }
  ].freeze
  CRITERION_KEYS = CRITERIA.map { |c| c[:key] }.freeze
  RATING_COLUMNS = CRITERION_KEYS.map { |k| "rating_#{k}" }.freeze

  PROGRESS = {
    "on_track"      => { label: "On track",      badge: "bg-primary-50 text-primary-700" },
    "some_concerns" => { label: "Some concerns", badge: "bg-amber-50 text-amber-700" },
    "not_on_track"  => { label: "Not on track",  badge: "bg-red-50 text-red-700" }
  }.freeze

  RECOMMENDATIONS = {
    "confirm"     => { label: "Confirm",          badge: "bg-primary-50 text-primary-700" },
    "extend"      => { label: "Extend probation", badge: "bg-blue-50 text-blue-700" },
    "not_confirm" => { label: "Don't confirm",    badge: "bg-red-50 text-red-700" }
  }.freeze

  STATUSES   = %w[upcoming due draft submitted skipped].freeze
  UNFINISHED = %w[upcoming due draft].freeze

  belongs_to :probation
  belongs_to :company
  belongs_to :employee_profile
  belongs_to :reviewer,     class_name: "User", optional: true
  belongs_to :acknowledger, class_name: "User", foreign_key: :hr_acknowledged_by, optional: true

  enum :status,         STATUSES.index_with(&:itself)
  enum :progress,       PROGRESS.keys.index_with(&:itself), prefix: :progress
  enum :recommendation, RECOMMENDATIONS.keys.index_with(&:itself), prefix: :recommend

  validates :status, inclusion: { in: STATUSES }
  validates :month_number, numericality: { only_integer: true, greater_than: 0 },
                           uniqueness: { scope: :probation_id }
  validates :due_on, presence: true
  RATING_COLUMNS.each do |col|
    validates col, numericality: { only_integer: true, in: 1..5 }, allow_nil: true
  end
  validates :recommended_extension_months, inclusion: { in: Probation::EXTENSION_OPTIONS }, allow_nil: true
  validate  :company_matches_probation
  validate  :submitted_is_read_only, on: :update

  # Run with `valid?(:submit)` / `save(context: :submit)`.
  validate :complete_for_submission, on: :submit

  scope :unfinished, -> { kept.where(status: UNFINISHED) }
  scope :unread,     -> { kept.submitted.where(hr_acknowledged_at: nil) }

  delegate :full_name, to: :employee_profile, allow_nil: true

  def self.status_for(due_on, today = Date.current)
    today >= due_on - WINDOW_DAYS ? "due" : "upcoming"
  end

  def unfinished?
    UNFINISHED.include?(status)
  end

  def window_opens_on
    due_on - WINDOW_DAYS
  end

  def window_open?(today = Date.current)
    today >= window_opens_on
  end

  def overdue?(today = Date.current)
    unfinished? && due_on < today
  end

  def days_overdue(today = Date.current)
    overdue?(today) ? (today - due_on).to_i : 0
  end

  # Open for writing: unfinished, window open and the probation still running.
  def editable?(today = Date.current)
    unfinished? && window_open?(today) && probation.open? && !deleted?
  end

  def unread_by_hr?
    submitted? && hr_acknowledged_at.nil?
  end

  def short_label
    final? ? "Final" : "M#{month_number}"
  end

  # "Month 2 of 3", "Final review · month 3 of 3"
  def label
    total = probation.total_months
    final? ? "Final review · month #{month_number} of #{total}" : "Month #{month_number} of #{total}"
  end

  def title
    final? ? "Final review · month #{month_number}" : "Month #{month_number} review"
  end

  def ratings
    CRITERION_KEYS.index_with { |k| self["rating_#{k}"] }
  end

  def rating_for(key)
    self["rating_#{key}"]
  end

  def average_rating
    values = ratings.values.compact
    values.any? ? (values.sum.to_d / values.size).round(1) : nil
  end

  def progress_label        = PROGRESS.dig(progress, :label)
  def progress_badge        = PROGRESS.dig(progress, :badge)
  def recommendation_badge  = RECOMMENDATIONS.dig(recommendation, :badge)

  def recommendation_label
    return nil unless recommendation
    return "Recommends: extend #{recommended_extension_months} #{'month'.pluralize(recommended_extension_months.to_i)}" if recommend_extend?
    "Recommends: #{RECOMMENDATIONS.dig(recommendation, :label).downcase}"
  end

  private

  def company_matches_probation
    return unless probation && company_id
    errors.add(:company, "must match the probation") if probation.company_id != company_id
  end

  def submitted_is_read_only
    return unless status_in_database == "submitted" && status == "submitted"
    changed_fields = changed - %w[hr_acknowledged_by hr_acknowledged_at updated_at final]
    errors.add(:base, "Submitted reviews are read-only") if changed_fields.any?
  end

  def complete_for_submission
    missing = CRITERIA.reject { |c| rating_for(c[:key]).to_i.between?(1, 5) }
    if missing.any?
      errors.add(:base, "Rate every area before submitting (missing: #{missing.map { |c| c[:label] }.join(', ')})")
    end
    errors.add(:progress,   "can't be blank") if progress.blank?
    errors.add(:going_well, "can't be blank") if going_well.blank?
    if progress.present? && !progress_on_track? && concerns.blank?
      errors.add(:concerns, "can't be blank when there are concerns")
    end
    if final?
      errors.add(:recommendation, "can't be blank") if recommendation.blank?
      errors.add(:justification,  "can't be blank") if justification.blank?
      if recommend_extend? && recommended_extension_months.blank?
        errors.add(:recommended_extension_months, "can't be blank when recommending an extension")
      end
    end
    errors.add(:base, "This review can't be submitted before #{window_opens_on.strftime('%-d %b %Y')}") unless window_open?
  end
end
