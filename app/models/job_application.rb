# One candidate applying for one opening (job_opening_id nil = general application),
# at one of the opening's studios (team).
# CVs are personal data: never link to their storage URL; serve them only
# through the authorised `cv` controller actions.
class JobApplication < ApplicationRecord
  belongs_to :company
  belongs_to :candidate
  belongs_to :job_opening,      optional: true
  belongs_to :team,             optional: true # the studio applied to
  belongs_to :employee_profile, optional: true
  belongs_to :adder, class_name: "User", foreign_key: :added_by, optional: true

  has_many :stage_changes, -> { order(created_at: :desc) },
           class_name: "ApplicationStageChange", dependent: :destroy
  has_many :notes, -> { order(created_at: :desc) },
           class_name: "ApplicationNote", dependent: :destroy
  has_many :interviews, -> { order(scheduled_at: :asc) }, dependent: :destroy

  has_one_attached :cv
  has_one_attached :cover_letter_file

  # One place for stage labels, column hints and badge colours.
  STAGES = {
    "new"          => { label: "New",          hint: "Not looked at yet",          badge: "bg-blue-100 text-blue-800",     dot: "bg-blue-500" },
    "shortlisted"  => { label: "Shortlisted",  hint: "Worth talking to",           badge: "bg-indigo-100 text-indigo-800", dot: "bg-indigo-500" },
    "interviewing" => { label: "Interviewing", hint: "Interview booked or done",   badge: "bg-purple-100 text-purple-800", dot: "bg-purple-500" },
    "on_hold"      => { label: "On hold",      hint: "Good, decision pending",     badge: "bg-amber-100 text-amber-800",   dot: "bg-amber-500" },
    "offer"        => { label: "Offer made",   hint: "Waiting for reply",          badge: "bg-teal-100 text-teal-800",     dot: "bg-teal-500" },
    "hired"        => { label: "Hired",        hint: "Accepted the offer",         badge: "bg-primary-50 text-primary-700", dot: "bg-primary-500" },
    "unsuccessful" => { label: "Unsuccessful", hint: "Not taking it further",      badge: "bg-red-50 text-red-700",        dot: "bg-red-500" },
    "withdrawn"    => { label: "Withdrawn",    hint: "The candidate pulled out",   badge: "bg-gray-100 text-gray-600",     dot: "bg-gray-400" }
  }.freeze

  ACTIVE_STAGES  = %w[new shortlisted interviewing on_hold offer].freeze
  CLOSED_STAGES  = %w[hired unsuccessful withdrawn].freeze
  MANAGER_STAGES = %w[shortlisted interviewing on_hold offer].freeze
  # Stages HR can pick when adding a CV by hand.
  STARTING_STAGES = %w[new shortlisted interviewing on_hold].freeze

  # Board: time-in-stage turns amber past these.
  NEW_STALE_DAYS     = 7
  ON_HOLD_STALE_DAYS = 14

  REJECTION_REASONS = {
    "not_enough_experience" => "Not enough experience",
    "skills_mismatch"       => "Skills don't match",
    "salary_expectations"   => "Salary expectations",
    "location"              => "Location",
    "role_filled"           => "Role filled",
    "other"                 => "Other"
  }.freeze

  SOURCES = {
    "careers_page" => "Careers page",
    "added_by_hr"  => "Added by HR",
    "referral"     => "Referral",
    "agency"       => "Agency",
    "linkedin"     => "LinkedIn",
    "job_board"    => "Job board",
    "walk_in"      => "Walk-in",
    "email"        => "Email",
    "other"        => "Other"
  }.freeze
  HR_SOURCES = %w[referral agency linkedin job_board walk_in email other].freeze

  CV_CONTENT_TYPES = {
    "application/pdf"    => "PDF",
    "application/msword" => "DOC",
    "application/vnd.openxmlformats-officedocument.wordprocessingml.document" => "DOCX"
  }.freeze
  MAX_FILE_SIZE = 10.megabytes

  enum :stage,  STAGES.keys.index_with(&:itself), prefix: :stage
  enum :source, SOURCES.keys.index_with(&:itself), prefix: :from

  attr_accessor :require_cv

  validates :stage,  inclusion: { in: STAGES.keys }
  validates :source, inclusion: { in: SOURCES.keys }
  validates :source_detail, length: { maximum: 120 }
  validates :rejection_reason, inclusion: { in: REJECTION_REASONS.keys }, allow_blank: true
  validates :rating, inclusion: { in: 1..5 }, allow_nil: true
  validates :cover_letter, length: { maximum: 10_000 }
  validate  :cv_present, if: :require_cv
  validate  :cv_file_allowed
  validate  :cover_letter_file_allowed
  validate  :belongs_to_same_company
  validate  :team_offered_by_opening, if: -> { team && will_save_change_to_team_id? }

  before_validation { self.stage_changed_at ||= Time.current }

  scope :active_stages, -> { where(stage: ACTIVE_STAGES) }
  scope :closed_stages, -> { where(stage: CLOSED_STAGES) }
  scope :general,       -> { where(job_opening_id: nil) }

  def self.stage_label(key) = STAGES.dig(key.to_s, :label) || key.to_s.humanize

  def stage_label      = self.class.stage_label(stage)
  def active?          = ACTIVE_STAGES.include?(stage)
  def closed?          = CLOSED_STAGES.include?(stage)
  def general?         = job_opening_id.nil?
  def opening_title    = job_opening&.title || "General applications"
  def studio_name      = team&.name

  # "Creative Photographer (Lekki Studio)"; nil for a general application.
  def opening_title_with_studio
    return nil unless job_opening
    studio_name ? "#{job_opening.title} (#{studio_name})" : job_opening.title
  end
  def source_label     = SOURCES[source]
  def rejection_reason_label = REJECTION_REASONS[rejection_reason]

  # "Referral · Ada O." / "Agency · Creative Recruit" / "Careers page"
  def source_line
    [source_label, source_detail.presence].compact.join(" · ")
  end

  def days_in_stage
    ((Time.current - stage_changed_at) / 1.day).floor
  end

  def time_in_stage_label
    d = days_in_stage
    d.zero? ? "Today" : "#{d} #{'day'.pluralize(d)}"
  end

  def stale?
    (stage_new? && days_in_stage > NEW_STALE_DAYS) ||
      (stage_on_hold? && days_in_stage > ON_HOLD_STALE_DAYS)
  end

  def cv_pdf?
    cv.attached? && cv.blob.content_type == "application/pdf"
  end

  def cv_type_label
    cv.attached? ? (CV_CONTENT_TYPES[cv.blob.content_type] || "FILE") : nil
  end

  def cv_size_display
    return nil unless cv.attached?
    size = cv.blob.byte_size
    size > 1.megabyte ? "#{'%.1f' % (size / 1.megabyte.to_f)} MB" : "#{[(size / 1.kilobyte), 1].max} KB"
  end

  def other_applications
    candidate.job_applications.where.not(id: id).includes(:job_opening).order(created_at: :desc)
  end

  # Content type from the file's bytes, not its name or the browser's claim.
  def self.sniff_content_type(io, filename)
    type = Marcel::MimeType.for(io)
    io.rewind if io.respond_to?(:rewind)
    # Older Word files are OLE containers; Marcel only names them "msword" when it sees the Word stream.
    type = "application/msword" if type == "application/x-ole-storage" && filename.to_s.downcase.end_with?(".doc")
    type
  end

  private

  def cv_present
    errors.add(:cv, "is required") unless cv.attached?
  end

  def cv_file_allowed
    check_file(:cv, "CV")
  end

  def cover_letter_file_allowed
    check_file(:cover_letter_file, "Cover letter file")
  end

  def check_file(name, label)
    change = attachment_changes[name.to_s]
    return unless change && public_send(name).attached?

    blob = public_send(name).blob
    if blob.byte_size > MAX_FILE_SIZE
      errors.add(name, "must be 10 MB or smaller")
      return
    end

    detected = detected_content_type(change.attachable, blob)
    unless CV_CONTENT_TYPES.key?(detected)
      errors.add(name, "must be a PDF, DOC or DOCX file")
      return
    end
    blob.content_type = detected
  end

  def detected_content_type(attachable, blob)
    io = if attachable.is_a?(Hash) then attachable[:io]
         elsif attachable.respond_to?(:tempfile) then attachable.tempfile
         elsif attachable.respond_to?(:read) then attachable
         end
    return blob.content_type if io.nil? && attachable.is_a?(ActiveStorage::Blob)
    return nil unless io
    io.rewind if io.respond_to?(:rewind)
    self.class.sniff_content_type(io, blob.filename.to_s)
  end

  def belongs_to_same_company
    errors.add(:candidate, "must belong to the company") if candidate && candidate.company_id != company_id
    errors.add(:job_opening, "must belong to the company") if job_opening && job_opening.company_id != company_id
    errors.add(:team, "must belong to the company") if team && team.company_id != company_id
  end

  def team_offered_by_opening
    return unless job_opening
    errors.add(:team, "isn't one of the studios for this role") unless job_opening.offers_team?(team)
  end
end
