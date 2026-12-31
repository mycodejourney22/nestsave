class LeaveRequest < ApplicationRecord
  belongs_to :employee_profile
  belongs_to :leave_type
  belongs_to :leave_balance, optional: true
  belongs_to :reviewer, class_name: "User",
             foreign_key: :reviewed_by, optional: true
  belongs_to :manager_reviewer, class_name: "User",
             foreign_key: :manager_reviewed_by, optional: true

  STATUSES = %w[pending manager_approved approved declined cancelled].freeze

  enum :status, {
    pending:          "pending",
    manager_approved: "manager_approved",
    approved:         "approved",
    declined:         "declined",
    cancelled:        "cancelled"
  }

  validates :start_date, :end_date, :total_days, presence: true
  validate  :end_date_after_start_date
  validate  :not_longer_than_a_year, on: :create
  validate  :sufficient_balance, if: :check_balance?
  validate  :no_overlapping_requests

  before_validation { self.requested_at ||= Time.current }
  before_validation :calculate_total_days

  delegate :user,    to: :employee_profile
  delegate :company, to: :employee_profile

  # Leave over New Year uses days from both years: { 2026 => 4, 2027 => 5 }
  def days_by_year
    return {} unless start_date && end_date && end_date >= start_date
    (start_date.year..end_date.year).to_h do |year|
      [year, days_between(Date.new(year, 1, 1), Date.new(year, 12, 31))]
    end
  end

  # How many days of this leave fall between two dates, both included.
  def days_between(from, to)
    ([end_date, to].min - [start_date, from].max).to_i.succ.clamp(0..)
  end

  private

  def calculate_total_days
    return unless start_date && end_date
    self.total_days = (end_date - start_date).to_i + 1
  end

  # Not when declining or cancelling: that must work whatever the balance is.
  def check_balance?
    leave_type&.requires_balance? && (pending? || manager_approved? || approved?)
  end

  def not_longer_than_a_year
    return unless start_date && end_date
    errors.add(:end_date, "must be within a year of the start date") if end_date > start_date + 1.year
  end

  def sufficient_balance
    return if leave_balance.nil? || errors.any?
    days_by_year.each do |year, days|
      balance = leave_balance if leave_balance.year == year
      balance ||= LeaveBalance.find_or_build(profile: employee_profile, leave_type: leave_type, year: year)
      # Next year's monthly days are counted up to when the leave starts.
      remaining = balance.remaining_days(on: year > Date.current.year ? start_date : Date.current)
      next if days <= remaining
      in_year = " for #{year}" if year != Date.current.year
      errors.add(:base, "Insufficient leave balance. You have #{remaining} days remaining#{in_year}.")
    end
  end

  def end_date_after_start_date
    return unless start_date && end_date
    errors.add(:end_date, "must be after start date") if end_date < start_date
  end

  def no_overlapping_requests
    return unless start_date && end_date
    overlapping = employee_profile.leave_requests
      .where(status: %w[pending manager_approved approved])
      .where.not(id: id)
      .where("start_date <= ? AND end_date >= ?", end_date, start_date)
    errors.add(:base, "You already have a leave request for this period") if overlapping.exists?
  end
end
