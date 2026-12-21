class Notification < ApplicationRecord
  belongs_to :user
  belongs_to :company, optional: true
  belongs_to :notifiable, polymorphic: true, optional: true

  CHANNELS = %w[email in_app].freeze
  EVENTS   = %w[
    savings_plan_submitted savings_plan_approved savings_plan_declined
    monthly_savings_confirmed
    withdrawal_requested withdrawal_approved withdrawal_declined
    advance_submitted advance_approved advance_declined
    advance_disbursed advance_repayment_deducted advance_settled
    leave_requested leave_approved leave_declined
    payslip_ready
    review_cycle_opened review_submitted review_reopened review_reminder
    okr_company_objective_activated okr_individual_objective_activated
    probation_review_submitted probation_review_reopened probation_review_reminder
    probation_decision_reminder probation_extended probation_decided probation_cancelled
    self_assessment_opened self_assessment_reminder self_assessment_reopened self_assessment_submitted
    check_in_opened check_in_reassigned check_in_reminder check_in_missed
    check_in_logged check_in_updated check_in_unconfirmed check_in_disputed
    check_in_requested check_in_monthly_report
  ].freeze

  enum :channel, { email: "email", in_app: "in_app" }

  validates :channel, inclusion: { in: CHANNELS }
  validates :event,   inclusion: { in: EVENTS }, allow_nil: true

  scope :unread,    -> { where(read: false) }
  scope :recent,    -> { order(created_at: :desc).limit(20) }
  scope :for_bell,  -> { where(channel: :in_app).where.not(title: nil).order(created_at: :desc) }

  def mark_read!
    update!(read: true, read_at: Time.current) unless read?
  end
end
