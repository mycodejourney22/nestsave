# One person's days for one leave type in one calendar year.
#
#   earned_days    what the leave type gives them: the full year at once, or
#                  month by month when the type accrues monthly
#   override_days  HR's correction on top of that, plus or minus
#   accrued_days   earned_days when the balance was created or last corrected;
#                  only used to know how many days HR granted
#   used_days      approved days that fall in this year
class LeaveBalance < ApplicationRecord
  belongs_to :employee_profile
  belongs_to :leave_type
  belongs_to :overrider, class_name: "User",
             foreign_key: :overridden_by, optional: true

  has_many :leave_requests, dependent: :nullify

  validates :year, presence: true,
            uniqueness: { scope: [:employee_profile_id, :leave_type_id] }

  before_update :log_override, if: :override_days_changed?

  def self.for_employee_this_year(profile)
    where(employee_profile: profile, year: Date.current.year)
  end

  # The saved balance, or an unsaved one with the leave type's defaults.
  def self.find_or_build(profile:, leave_type:, year:)
    find_by(employee_profile: profile, leave_type: leave_type, year: year) ||
      build_default(profile: profile, leave_type: leave_type, year: year)
  end

  def self.build_default(profile:, leave_type:, year:)
    new(employee_profile: profile, leave_type: leave_type, year: year,
        total_days: leave_type.default_days).tap { |b| b.accrued_days = b.earned_days }
  end

  def earned_days(on: Date.current)
    return total_days unless leave_type.accrues_monthly?
    on     = on.clamp(Date.new(year, 1, 1), Date.new(year, 12, 31))
    start  = employee_profile.employment_start_date
    months = (on.year * 12 + on.month) - (start.year * 12 + start.month)
    (months.clamp(0, on.month) * total_days / 12).round(1)
  end

  # Earned days plus HR's correction. Days HR adds early (all 21 in January, say)
  # aren't earned a second time: the total stops at the yearly days, or at what
  # HR granted if that is more.
  def allowance(on: Date.current)
    sum = earned_days(on: on) + override_days
    return sum unless override_days.positive?
    [sum, [total_days, accrued_days + override_days].max].min
  end

  def full_year_allowance
    allowance(on: Date.new(year, 12, 31))
  end

  def remaining_days(on: Date.current)
    (allowance(on: on) - used_days).round(1)
  end

  private

  def log_override
    self.overridden_at = Time.current
  end
end
