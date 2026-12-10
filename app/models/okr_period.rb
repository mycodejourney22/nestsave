# A period OKRs are set for, e.g. "Q1 2027". Created by the super admin.
# Upcoming and active come from the dates; only "closed" is stored.
class OkrPeriod < ApplicationRecord
  belongs_to :company
  belongs_to :creator, class_name: "User", foreign_key: :created_by, optional: true
  has_many :objectives, -> { kept }, dependent: :destroy

  STATUSES = %w[open closed].freeze
  DISPLAY_STATUSES = { "upcoming" => "Upcoming", "active" => "Active", "closed" => "Closed" }.freeze

  validates :name, presence: true, length: { maximum: 60 },
                   uniqueness: { scope: :company_id, conditions: -> { where(deleted_at: nil) }, case_sensitive: false }
  validates :starts_on, :ends_on, presence: true
  validates :status, inclusion: { in: STATUSES }
  validate  :ends_after_start

  scope :ordered, -> { kept.order(starts_on: :desc, ends_on: :asc) }

  # The period the picker opens on: a current open one (the shortest, so a
  # quarter comes before the full year), else the next upcoming, else the latest.
  def self.default_for(company, today: Date.current)
    periods = company_scope(company)
    periods.where(status: "open").where("starts_on <= ? AND ends_on >= ?", today, today).order(:ends_on).first ||
      periods.where(status: "open").where("starts_on > ?", today).order(:starts_on).first ||
      periods.order(ends_on: :desc).first
  end

  def self.company_scope(company)
    kept.where(company_id: company.id)
  end

  # Quick-create suggestions.
  def self.next_quarter(company, today: Date.current)
    starts = today.beginning_of_quarter
    starts = starts.next_quarter while company_scope(company).where("lower(name) = ?", quarter_name(starts).downcase).exists?
    new(name: quarter_name(starts), starts_on: starts, ends_on: starts.end_of_quarter)
  end

  def self.full_year(company, today: Date.current)
    year = today.year
    year += 1 while company_scope(company).where("lower(name) = ?", "#{year}").exists?
    new(name: year.to_s, starts_on: Date.new(year, 1, 1), ends_on: Date.new(year, 12, 31))
  end

  def self.quarter_name(date)
    "Q#{(date.month - 1) / 3 + 1} #{date.year}"
  end

  def closed? = status == "closed"
  def open?   = !closed?

  def display_status(today = Date.current)
    return "closed" if closed?
    starts_on > today ? "upcoming" : "active"
  end

  def display_status_label(today = Date.current) = DISPLAY_STATUSES[display_status(today)]

  # "Q1 2027 · 1 Jan – 31 Mar"
  def label
    "#{name} · #{starts_on.strftime('%-d %b')} – #{ends_on.strftime('%-d %b')}"
  end

  private

  def ends_after_start
    return unless starts_on && ends_on
    errors.add(:ends_on, "must be after the start date") if ends_on <= starts_on
  end
end
