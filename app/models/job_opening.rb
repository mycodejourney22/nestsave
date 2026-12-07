# A role HR is hiring for. Drafts are HR-only; open roles appear on the
# company's public careers page (see .publicly_open). Description fields are
# plain text: lines starting with "- " render as bullets (RecruitmentHelper#format_job_text).
class JobOpening < ApplicationRecord
  belongs_to :company
  belongs_to :department,     optional: true
  belongs_to :hiring_need,    optional: true
  belongs_to :hiring_manager, class_name: "User", optional: true
  belongs_to :creator, class_name: "User", foreign_key: :created_by, optional: true
  belongs_to :updater, class_name: "User", foreign_key: :updated_by, optional: true

  has_many :job_applications, -> { kept }
  has_many :job_opening_teams, dependent: :destroy
  has_many :teams, through: :job_opening_teams

  # Studios are teams. HR ticks one or more studios, or "All studios" (all_teams),
  # which also covers studios added later; applicants pick one (JobApplication#team).

  SUMMARY_MAX = 280

  WORK_ARRANGEMENTS = { "on_site" => "On-site", "hybrid" => "Hybrid", "remote" => "Remote" }.freeze
  SALARY_PERIODS    = { "year" => "a year", "month" => "a month", "day" => "a day", "hour" => "an hour" }.freeze
  COVER_LETTER_MODES = { "optional" => "Optional", "required" => "Required", "hidden" => "Don't ask" }.freeze
  EMPLOYMENT_TYPES  = EmployeeProfile::EMPLOYMENT_TYPES

  # Fields that must be filled in before an opening can be published.
  PUBLISH_FIELDS = %i[title teams employment_type summary description responsibilities requirements].freeze

  enum :status,            { draft: "draft", open: "open", closed: "closed" }
  enum :work_arrangement,  WORK_ARRANGEMENTS.keys.index_with(&:itself), prefix: :work
  enum :salary_period,     SALARY_PERIODS.keys.index_with(&:itself),    prefix: :per
  enum :cover_letter_mode, COVER_LETTER_MODES.keys.index_with(&:itself), prefix: :cover_letter

  validates :title, presence: true, length: { maximum: 120 }
  validates :slug,  presence: true,
                    format: { with: /\A[a-z0-9]+(?:-[a-z0-9]+)*\z/, message: "can only use lowercase letters, numbers and hyphens" }
  validate  :slug_unique_in_company
  validates :summary, length: { maximum: SUMMARY_MAX }
  validates :employment_type, inclusion: { in: EMPLOYMENT_TYPES }, allow_blank: true
  validates :positions_count, numericality: { only_integer: true, greater_than_or_equal_to: 1 }
  validates :salary_min, :salary_max, numericality: { greater_than_or_equal_to: 0 }, allow_nil: true
  validate  :salary_range_order
  validate  :references_belong_to_company

  # Run with save(context: :publish) / valid?(:publish).
  with_options on: :publish do
    validate  :studios_chosen
    validates :employment_type, :summary, :description, :responsibilities, :requirements, presence: true
    validate  :closes_on_in_future
  end

  before_validation :normalise_slug
  after_save :save_studio_ids
  before_validation :generate_slug, if: -> { slug.blank? && title.present? }

  # Openings for a studio: those that list it, plus "All studios" ones.
  scope :for_team, ->(team_id) {
    where(all_teams: true).or(where(id: JobOpeningTeam.where(team_id: team_id).select(:job_opening_id)))
  }

  scope :publicly_open, -> { kept.open.where("closes_on IS NULL OR closes_on >= ?", Date.current) }

  # Open roles: soonest closing first, "open until filled" last.
  scope :ordered_for_status, ->(status) {
    case status.to_s
    when "draft"  then order(updated_at: :desc)
    when "closed" then order(closed_at: :desc)
    else order(Arel.sql("closes_on IS NULL, closes_on ASC, title ASC"))
    end
  }

  def self.human_attribute_name(attr, options = {})
    attr.to_s == "teams" ? "Studios" : super
  end

  def self.unique_slug_for(company, base, except_id: nil)
    base = base.to_s.parameterize.presence || "role"
    scope = company.job_openings.kept
    scope = scope.where.not(id: except_id) if except_id
    candidate = base
    n = 1
    candidate = "#{base}-#{n += 1}" while scope.exists?(slug: candidate)
    candidate
  end

  # Assigned from the form; saved after the opening (so a failed save changes nothing).
  def studio_ids=(ids)
    @studio_ids = Array(ids).compact_blank.uniq
  end

  def studio_ids
    @studio_ids || job_opening_teams.map(&:team_id)
  end

  # The studios an applicant can choose from, by name.
  def available_teams
    scope = all_teams? ? Team.where(company_id: company_id) : Team.where(id: studio_ids)
    scope.active.order(:name)
  end

  def offers_team?(team)
    team.present? && available_teams.exists?(id: team.id)
  end

  def studios_label
    return "All studios" if all_teams?
    available_teams.map(&:name).join(", ").presence
  end

  def published?
    opened_at.present?
  end

  def slug_locked?
    published?
  end

  def closing_date_passed?
    closes_on.present? && closes_on < Date.current
  end

  def publicly_visible?
    open? && !closing_date_passed? && !deleted?
  end

  def accepts_cover_letter?
    !cover_letter_hidden?
  end

  def missing_publish_fields
    valid?(:publish)
    PUBLISH_FIELDS.select { |f| errors.attribute_names.include?(f) } +
      (errors.attribute_names.include?(:closes_on) ? [:closes_on] : [])
  end

  # ── Display ──────────────────────────────────────────────────

  def employment_type_label
    employment_type.present? ? employment_type.humanize : nil
  end

  def work_arrangement_label
    WORK_ARRANGEMENTS[work_arrangement]
  end

  def salary_display
    return nil if salary_min.blank? && salary_max.blank?
    period = SALARY_PERIODS[salary_period]
    if salary_min.present? && salary_max.present? && salary_min != salary_max
      "#{money(salary_min)} – #{money(salary_max)} #{period}"
    elsif salary_min.present? && salary_max.present?
      "#{money(salary_min)} #{period}"
    elsif salary_max.present?
      "Up to #{money(salary_max)} #{period}"
    else
      "From #{money(salary_min)} #{period}"
    end
  end

  def closing_display
    closes_on ? "Closes #{closes_on.strftime('%-d %b %Y')}" : "Open until filled"
  end

  # "<studios> · <employment type> · <work arrangement>, <location>"
  def meta_line
    where = [work_arrangement_label, location.presence].compact.join(", ")
    [studios_label, employment_type_label, where.presence].compact.join(" · ")
  end

  def public_meta_line
    [meta_line.presence, closing_display].compact.join(" · ")
  end

  def status_label
    status.humanize
  end

  private

  def money(amount)
    symbol = company&.currency_symbol.presence || "£"
    precision = amount.to_d.frac.zero? ? 0 : 2
    ActiveSupport::NumberHelper.number_to_currency(amount, unit: symbol, precision: precision, delimiter: ",")
  end

  def save_studio_ids
    return if @studio_ids.nil? && !all_teams?
    wanted = all_teams? ? [] : @studio_ids
    job_opening_teams.where.not(team_id: wanted).destroy_all
    (wanted - job_opening_teams.reload.map(&:team_id)).each { |id| job_opening_teams.create!(team_id: id) }
    job_opening_teams.reset
    @studio_ids = nil
  end

  def studios_chosen
    errors.add(:teams, :blank) unless all_teams? || studio_ids.any?
  end

  def normalise_slug
    self.slug = slug.to_s.parameterize.presence if will_save_change_to_slug?
  end

  def generate_slug
    return unless company
    self.slug = self.class.unique_slug_for(company, title, except_id: id)
  end

  def slug_unique_in_company
    return if slug.blank? || company_id.blank?
    clash = JobOpening.kept.where(company_id: company_id, slug: slug)
    clash = clash.where.not(id: id) if persisted?
    errors.add(:slug, "is already used by another opening") if clash.exists?
  end

  def salary_range_order
    return if salary_min.blank? || salary_max.blank?
    errors.add(:salary_max, "must be the same as or more than the minimum") if salary_max < salary_min
  end

  # Checked when publishing or reopening, or when the date itself is edited:
  # HR can still edit other fields of a live role whose closing date has passed.
  def closes_on_in_future
    return unless closes_on.present? && closes_on < Date.current
    return unless new_record? || will_save_change_to_closes_on? || will_save_change_to_status?
    errors.add(:closes_on, "must be in the future")
  end

  def references_belong_to_company
    return unless company_id
    if @studio_ids.present? && Team.kept.where(id: @studio_ids, company_id: company_id).count != @studio_ids.size
      errors.add(:teams, "must belong to the company")
    end
    errors.add(:department, "must belong to the company")  if department && department.company_id != company_id
    errors.add(:hiring_need, "must belong to the company") if hiring_need && hiring_need.company_id != company_id
    if hiring_manager_id.present? &&
       !CompanyMembership.kept.where(company_id: company_id, user_id: hiring_manager_id).exists?
      errors.add(:hiring_manager, "must be a member of the company")
    end
  end
end
