module SelfAssessments
  # Self-assessment notifications (in-app + email).
  #
  # The employee only ever hears about their OWN self-assessment (open,
  # reminder, sent back by HR). Nothing here may mention the manager's
  # performance review, its scores or its status.
  module Notifier
    EMPLOYEE_EVENTS = %w[self_assessment_opened self_assessment_reminder self_assessment_reopened].freeze

    module_function

    def deliver(user:, company:, title:, body:, link:, event:)
      return unless user
      NotificationService.create(user: user, company: company, title: title, body: body,
                                 link: link, category: "self_assessment", event: event)
    end

    def date(value) = value&.strftime("%-d %b %Y")

    def employee_link(sa)  = "/#{sa.company.slug}/employee/self_assessments/#{sa.id}/edit"
    def manager_link(sa)   = "/#{sa.company.slug}/manager/self_assessments/#{sa.id}"

    # The employee's team manager, if they have one and it isn't themselves.
    def team_manager_for(sa)
      profile = sa.employee_profile
      return nil unless profile.team_id
      manager = sa.company.company_memberships.active.team_manager
                  .where(team_id: profile.team_id).where.not(user_id: nil)
                  .includes(:user).order(:created_at).first
      return nil if manager.nil? || manager.user_id == profile.company_membership.user_id
      manager.user
    end
  end
end
