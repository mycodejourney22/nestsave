module ViewAs
  # Returns the membership the app should act on for this request.
  #
  # A super admin can preview the app as another role ("View as"). The preview
  # lives only in the session:
  #   session[:view_as] = { "company_id" => ..., "user_id" => ..., "role" => "team_manager" }
  # and is applied to a fresh, read-only copy of the real membership, so the
  # database row is never written.
  class EffectiveMembership
    ROLES       = %w[hr_admin team_manager employee].freeze
    SESSION_KEY = :view_as

    def self.call(real_membership:, company:, session:)
      new(real_membership, company, session).call
    end

    # The team a "Team manager" preview manages: the company's first active team.
    def self.preview_team(company)
      Team.active.where(company: company).order(:name).first
    end

    def initialize(real_membership, company, session)
      @real    = real_membership
      @company = company
      @session = session
    end

    def call
      preview = @session[SESSION_KEY]
      return @real if preview.blank?

      # Only a real super admin can preview. Anyone else (including a super
      # admin who was demoted or suspended) loses the preview.
      return clear! unless @real&.super_admin? && preview.is_a?(Hash)

      role = preview["role"].to_s
      return clear! unless ROLES.include?(role) && preview["user_id"].to_s == @real.user_id.to_s

      # A preview set in another company doesn't apply here, but is kept.
      return @real unless preview["company_id"].to_s == @company.id.to_s

      build(role) || clear!
    end

    private

    def build(role)
      membership = CompanyMembership.find(@real.id) # fresh object, shares no state with @real

      case role
      when "hr_admin"
        membership.role = "hr_admin"
      when "team_manager"
        team = self.class.preview_team(@company) or return nil
        membership.role    = "team_manager"
        membership.team_id = team.id
      when "employee"
        return nil unless membership.employee_profile
        membership.role = "employee"
      end

      membership.readonly!
      membership
    end

    def clear!
      @session.delete(SESSION_KEY)
      @real
    end
  end
end
