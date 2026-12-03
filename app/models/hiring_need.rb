class HiringNeed < ApplicationRecord
  belongs_to :review_cycle
  belongs_to :company
  belongs_to :team, optional: true
  belongs_to :creator, class_name: "User", foreign_key: :created_by, optional: true

  REASONS = { "backfill" => "Backfill", "skill_gap" => "Skill gap", "growth" => "Growth" }.freeze
  enum :reason, REASONS.keys.index_with(&:itself)

  validates :role_title, presence: true
  validates :reason, inclusion: { in: REASONS.keys }
  validate  :company_matches_cycle

  def reason_label = REASONS[reason]

  private

  def company_matches_cycle
    return unless review_cycle && company_id
    errors.add(:company, "must match the review cycle") if review_cycle.company_id != company_id
    errors.add(:team, "must belong to the company") if team && team.company_id != company_id
  end
end
