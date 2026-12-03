# One person, de-duplicated by email within a company. Holds personal data:
# soft-deleted (and CVs purged) on request or when retention expires.
class Candidate < ApplicationRecord
  belongs_to :company
  has_many :job_applications, -> { kept }

  validates :first_name, :last_name, presence: true, length: { maximum: 80 }
  validates :email, presence: true, length: { maximum: 254 },
                    format: { with: URI::MailTo::EMAIL_REGEXP }
  validates :phone, length: { maximum: 40 }
  validates :linkedin_url, length: { maximum: 500 },
                           format: { with: %r{\Ahttps?://\S+\z}i, message: "must start with http:// or https://" },
                           allow_blank: true
  validate  :email_unique_in_company

  before_validation :normalise

  def self.find_by_email(company, email)
    company.candidates.kept.find_by("lower(email) = ?", email.to_s.strip.downcase)
  end

  def full_name
    "#{first_name} #{last_name}".strip
  end

  def initials
    [first_name, last_name].map { |n| n.to_s[0] }.join.upcase
  end

  def contact_line
    [email, phone.presence, location.presence].compact.join(" · ")
  end

  # Soft delete plus purge every CV and cover letter file.
  def erase!
    transaction do
      JobApplication.where(candidate_id: id).find_each do |app|
        app.cv.purge_later if app.cv.attached?
        app.cover_letter_file.purge_later if app.cover_letter_file.attached?
        app.update_columns(deleted_at: Time.current) unless app.deleted?
      end
      soft_delete!
    end
  end

  private

  def normalise
    self.email      = email.to_s.strip.downcase
    self.first_name = first_name.to_s.strip
    self.last_name  = last_name.to_s.strip
    self.phone      = phone.to_s.strip.presence
    self.linkedin_url = linkedin_url.to_s.strip.presence
  end

  def email_unique_in_company
    return if email.blank? || company_id.blank?
    clash = Candidate.kept.where(company_id: company_id).where("lower(email) = ?", email)
    clash = clash.where.not(id: id) if persisted?
    errors.add(:email, "already belongs to another candidate") if clash.exists?
  end
end
