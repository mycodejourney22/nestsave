class Company < ApplicationRecord
  has_many :company_memberships, -> { kept }, dependent: :destroy
  has_many :users, through: :company_memberships
  # Who is at the top of the organogram when there are several super admins.
  # Nil means the default: see OrgChart::Owner.
  belongs_to :owner_membership, class_name: "CompanyMembership", optional: true
  has_many :departments,  -> { kept }, dependent: :destroy
  has_many :teams,        -> { kept }, dependent: :destroy
  has_many :leave_types,  dependent: :destroy
  has_many :payroll_runs, dependent: :destroy
  has_many :review_cycles,       -> { kept }, dependent: :destroy
  has_many :performance_reviews, -> { kept }, dependent: :destroy
  has_many :check_ins,           -> { kept }
  has_many :hiring_needs,        dependent: :destroy
  has_many :job_openings,        -> { kept }
  has_many :candidates,          -> { kept }
  has_many :job_applications,    -> { kept }

  validates :name,          presence: true
  validates :slug,          presence: true, uniqueness: true,
                            format: { with: /\A[a-z0-9\-]+\z/, message: "only lowercase letters, numbers and hyphens" }
  validates :payroll_email, presence: true, format: { with: URI::MailTo::EMAIL_REGEXP }
  validates :payroll_day,   presence: true, numericality: { only_integer: true, in: 1..28 }
  validates :candidate_retention_months, numericality: { only_integer: true, in: 1..36 }
  validates :careers_intro, length: { maximum: 2_000 }
  validates :check_in_reminder_day, numericality: { only_integer: true, in: 1..25 }
  validates :timezone,      presence: true, inclusion: { in: ActiveSupport::TimeZone.all.map(&:name) }

  validate :owner_is_an_active_super_admin, if: -> { owner_membership_id.present? && will_save_change_to_owner_membership_id? }

  before_validation :generate_slug, if: -> { slug.blank? && name.present? }

  before_create -> { self.check_ins_start_on ||= Date.current.next_month.beginning_of_month }

  scope :active, -> { kept.where(active: true) }

  def hr_admins
    company_memberships.hr_admins.includes(:user).map(&:user)
  end

  private

  def owner_is_an_active_super_admin
    return if CompanyMembership.active.super_admin.exists?(id: owner_membership_id, company_id: id)
    errors.add(:base, "The owner must be an active super admin in this company.")
  end

  def generate_slug
    self.slug = name.downcase.gsub(/[^a-z0-9]+/, "-").gsub(/\A-|-\z/, "")
  end
end
