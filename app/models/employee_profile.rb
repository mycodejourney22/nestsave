class EmployeeProfile < ApplicationRecord
  belongs_to :company_membership
  belongs_to :department, optional: true
  belongs_to :team, optional: true

  has_many :employment_histories, dependent: :destroy
  has_many :emergency_contacts,   dependent: :destroy
  has_many :salary_histories,     dependent: :destroy
  has_many :bank_details,         dependent: :destroy
  has_many :documents,            -> { kept }, dependent: :destroy
  has_many :employee_references,  dependent: :destroy
  has_many :leave_balances,       dependent: :destroy
  has_many :leave_requests,       dependent: :destroy
  has_many :rota_entries,         dependent: :destroy
  has_many :performance_reviews,  -> { kept }, dependent: :destroy
  # Confidential: HR and the reviewing manager only.
  has_many :probations,           -> { kept }, dependent: :destroy
  has_many :self_assessments,     -> { kept }, dependent: :destroy

  EMPLOYMENT_TYPES = %w[full_time part_time contractor].freeze

  enum :employment_type, {
    full_time:  "full_time",
    part_time:  "part_time",
    contractor: "contractor"
  }

  validates :employment_type,       presence: true, inclusion: { in: EMPLOYMENT_TYPES }
  validates :employment_start_date, presence: true
  validates :employee_number,       presence: true, uniqueness: true

  before_validation :generate_employee_number, on: :create
  # Moves an open probation's dates when nothing has been submitted yet.
  after_update_commit :reschedule_probation, if: :saved_change_to_employment_start_date?

  delegate :user, :company, to: :company_membership, allow_nil: true
  delegate :full_name,      to: :user, allow_nil: true

  def current_salary
    salary_histories.order(effective_date: :desc).first&.amount
  end

  def active_bank_detail
    bank_details.find_by(active: true)
  end

  def employment_type_label
    employment_type.humanize.gsub("_", " ")
  end

  def company_wide?
    team_id.nil?
  end

  def open_probation
    probations.open.order(created_at: :desc).first
  end

  private

  def reschedule_probation
    Probations::RescheduleService.call(profile: self)
  end

  def generate_employee_number
    self.employee_number ||= unused_employee_number
  end

  # Numbers are unique across all companies, including soft-deleted profiles.
  # Six digits, because the November 2026 bot sign-ups used up much of the old
  # four-digit range and new employees then failed with "already been taken".
  def unused_employee_number
    loop do
      number = "EMP-#{SecureRandom.random_number(900_000) + 100_000}"
      return number unless EmployeeProfile.exists?(employee_number: number)
    end
  end
end
