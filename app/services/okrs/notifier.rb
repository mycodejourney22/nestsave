module Okrs
  # In-app OKR notifications. Only super admins, HR admins and team managers
  # are ever notified: never an employee.
  module Notifier
    module_function

    def hr_and_managers(company, except_user_ids: [])
      company.company_memberships.active
             .where(role: %w[hr_admin team_manager]).where.not(user_id: nil)
             .where.not(user_id: except_user_ids.compact).includes(:user)
    end

    def super_admins(company, except_user_ids: [])
      company.company_memberships.active
             .where(role: "super_admin").where.not(user_id: nil)
             .where.not(user_id: except_user_ids.compact).includes(:user)
    end

    def deliver(memberships, company:, title:, link:, event:, body: nil)
      memberships.each do |m|
        next if m.employee? # defensive: OKRs never reach employees
        NotificationService.create(user: m.user, company: company, title: title, body: body,
                                   link: link, category: "okr", event: event)
      end
    end

    def objective_link(objective)
      "/#{objective.company.slug}/okrs/objectives/#{objective.id}"
    end
  end
end
