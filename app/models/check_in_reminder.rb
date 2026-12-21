# One row per automatic check-in message sent, so the daily job is idempotent.
# check_in is nil only for the owner's monthly report.
class CheckInReminder < ApplicationRecord
  KINDS = %w[opened reassigned reminder last_days missed unconfirmed monthly_report].freeze

  belongs_to :company
  belongs_to :check_in, optional: true

  validates :kind, inclusion: { in: KINDS }
  validates :sent_on, presence: true

  # Records that a message is going out today. Returns the check-ins that
  # weren't already recorded: only those should be sent.
  def self.claim(check_ins, kind:, on:)
    return [] if check_ins.empty?
    rows = check_ins.map { |c| { company_id: c.company_id, check_in_id: c.id, kind: kind, sent_on: on } }
    ids  = insert_all(rows, returning: :check_in_id).rows.flatten
    check_ins.select { |c| ids.include?(c.id) }
  end

  def self.claim_company(company, kind:, on:)
    insert_all([{ company_id: company.id, check_in_id: nil, kind: kind, sent_on: on }], returning: :id).rows.any?
  end
end
