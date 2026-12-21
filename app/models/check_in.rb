# One monthly check-in between a manager and a direct report. The manager logs
# it and the report confirms it. Who can read what is in CheckInPolicy: the
# private note never reaches the report or HR, and HR sees the status only.
# (OKR progress updates are KeyResultCheckIn, which is unrelated.)
class CheckIn < ApplicationRecord
  STATUSES = %w[due logged confirmed missed cancelled].freeze
  FORMATS  = { "in_person" => "In person", "call" => "Call", "video" => "Video" }.freeze
  # Shared fields with their form prompts.
  NOTES = {
    "going_well"        => ["Going well", "Wins since last time"],
    "blockers"          => ["Blockers", "What's in the way, what support is needed"],
    "feedback_given"    => ["Feedback given", "One thing to keep doing, one thing to change"],
    "recognition_given" => ["Recognition given", "A specific win you thanked them for"],
    "agreed_actions"    => ["Agreed actions", "Who does what by when"]
  }.freeze
  # Changing any of these after the report confirmed asks them to confirm again.
  SHARED_FIELDS = [*NOTES.keys, "held_on", "format", "key_result_ids"].freeze
  GRACE_DAYS         = 7 # to log a missed one, or edit a confirmed one
  CONFIRM_AFTER_DAYS = 5
  MAX_NOTE           = 5_000

  belongs_to :company
  belongs_to :manager_membership, class_name: "CompanyMembership"
  belongs_to :report_membership,  class_name: "CompanyMembership"
  has_many :reminders, class_name: "CheckInReminder", dependent: :delete_all

  enum :status, STATUSES.index_with(&:itself)
  enum :format, FORMATS.keys.index_with(&:itself), prefix: :format

  validates :month, presence: true
  validates :agreed_actions, presence: { message: "are required" }, if: :held?
  validates :format, presence: { message: "is required" }, if: :held?
  validates(*NOTES.keys, :private_note, :dispute_note, length: { maximum: MAX_NOTE })
  validate :month_is_the_first
  validate :held_on_is_allowed, if: -> { held? && (will_save_change_to_held_on? || held_on.nil?) }
  validate :two_people_in_the_company, if: -> { will_save_change_to_manager_membership_id? || will_save_change_to_report_membership_id? }

  scope :for_month, ->(date) { where(month: date.beginning_of_month) }
  scope :disputed,  -> { logged.where.not(disputed_at: nil) }

  def manager_name = manager_membership.display_name
  def report_name  = report_membership.display_name
  def month_name   = month.strftime("%B")
  def month_label  = month.strftime("%B %Y")
  def last_day     = month.end_of_month

  def held?        = logged? || confirmed?
  def disputed?    = logged? && disputed_at.present?
  # A disputed check-in doesn't count until the report confirms it.
  def done?        = held? && !disputed?
  def logged_late? = held? && missed_at.present?

  def last_held_on = last_day + GRACE_DAYS

  def loggable?(today = Date.current)
    (due? || missed?) && today.between?(month, last_day + GRACE_DAYS)
  end

  def editable?(today = Date.current)
    logged? || (confirmed? && today <= confirmed_at.to_date + GRACE_DAYS)
  end

  private

  def month_is_the_first
    errors.add(:month, "must be the first of the month") if month && month.day != 1
  end

  def held_on_is_allowed
    if held_on.nil?
      errors.add(:base, "Enter the date you held it")
    elsif held_on > Date.current
      errors.add(:base, "The date held can't be in the future")
    elsif month && !held_on.between?(month, last_held_on)
      errors.add(:base, "The date held must be in #{month_label} or up to #{GRACE_DAYS} days after it")
    end
  end

  def two_people_in_the_company
    if [manager_membership, report_membership].compact.any? { |m| m.company_id != company_id }
      errors.add(:base, "Both people must be in this company")
    elsif manager_membership_id == report_membership_id
      errors.add(:base, "Someone can't check in with themselves")
    end
  end
end
