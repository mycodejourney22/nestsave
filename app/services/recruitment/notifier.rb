module Recruitment
  # In-app notifications for HR and managers only. Never employees.
  module Notifier
    module_function

    def new_application(application)
      company = application.company
      routes  = Rails.application.routes.url_helpers
      link    = routes.admin_job_application_path(company.slug, application)
      title   = "New application: #{application.candidate.full_name} for " \
                "#{application.opening_title_with_studio || application.opening_title}"

      company.company_memberships.active.where(role: %w[hr_admin super_admin]).includes(:user).each do |m|
        NotificationService.create(user: m.user, company: company, title: title,
                                   category: "recruitment", link: link)
      end
    end

    def interview_scheduled(interview)
      application = interview.job_application
      company     = application.company
      user        = interview.interviewer
      return unless user

      membership = user.active_membership_for(company)
      return unless membership&.team_manager_or_above?

      routes = Rails.application.routes.url_helpers
      link = if membership.hr_or_above?
               routes.admin_job_application_path(company.slug, application)
             else
               routes.manager_job_application_path(company.slug, application)
             end
      when_text = interview.scheduled_at.in_time_zone(company.timezone).strftime("%a %-d %b, %H:%M")
      NotificationService.create(
        user: user, company: company, category: "recruitment", link: link,
        title: "Interview: #{application.candidate.full_name} (#{application.opening_title})",
        body:  "#{interview.mode_label}, #{when_text}"
      )
    end
  end
end
