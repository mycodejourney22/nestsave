# Anonymous company feedback (self-assessment section 4).
#
# There is deliberately no link to a user, membership, employee profile or
# self-assessment, and no timestamp. Results are only ever shown as totals for
# groups of at least MIN_GROUP_SIZE responses (see SelfAssessments::CompanyFeedbackResults).
# Never log the contents of these rows.
class CompanyFeedbackResponse < ApplicationRecord
  MIN_GROUP_SIZE = 5

  belongs_to :review_cycle
  belongs_to :company
  belongs_to :team, optional: true

  FIELDS         = SelfAssessment::Questions::COMPANY.keys.freeze
  COMMENT_FIELDS = %w[recommend_reason likes_most likes_least tools_missing management_suggestions].freeze

  validates :recommend_score, numericality: { only_integer: true, in: 0..10 }, allow_nil: true
  validates :feels_informed,  numericality: { only_integer: true, in: 1..5 },  allow_nil: true
  validates :has_tools, inclusion: { in: SelfAssessment::Questions::CHOICES["has_tools"].keys }, allow_nil: true
  validates :sees_self_here_next_year,
            inclusion: { in: SelfAssessment::Questions::CHOICES["sees_self_here_next_year"].keys }, allow_nil: true
  validate  :company_matches_cycle
  validate  :something_answered

  # Never print answers in logs, consoles or error reports.
  self.filter_attributes += FIELDS

  def self.clean(params)
    raw = params.respond_to?(:to_unsafe_h) ? params.to_unsafe_h : params.to_h
    raw.stringify_keys.slice(*FIELDS).transform_values { |v| v.to_s.strip.presence }
  end

  def self.answered?(attrs)
    attrs.values.any?(&:present?)
  end

  private

  def company_matches_cycle
    return unless review_cycle && company_id
    errors.add(:company, "must match the review cycle") if review_cycle.company_id != company_id
  end

  def something_answered
    errors.add(:base, "No company feedback given") if FIELDS.all? { |f| self[f].blank? }
  end
end
