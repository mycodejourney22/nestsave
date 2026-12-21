module CheckIns
  # Sends check-in messages, in-app and by email. Notes are never included,
  # except a dispute note, which goes to the manager and the owner.
  module Notifier
    module_function

    # The pair's manager, or HR when that person is no longer active and
    # nobody has replaced them (there is no owner). Never the report.
    def manager_users(check_in)
      manager = check_in.manager_membership
      users   = active?(manager) ? [manager.user] : hr_users(check_in.company)
      without_report(users, check_in)
    end

    # The manager and the owner, once each.
    def manager_and_owner(check_in)
      without_report(manager_users(check_in) + owner_users(check_in.company), check_in)
    end

    def report_users(check_in)
      active?(check_in.report_membership) ? [check_in.report_membership.user].compact : []
    end

    def owner_users(company) = [OrgChart::Owner.for(company)&.user].compact

    def super_admin_users(company) = users_with_role(company, "super_admin")
    def hr_users(company)          = users_with_role(company, "hr_admin")

    def users_with_role(company, role)
      company.company_memberships.active.where(role: role).includes(:user).filter_map(&:user)
    end

    def deliver(users, company:, title:, link:, event:, body: nil, email: true)
      users.compact.uniq(&:id).each do |user|
        NotificationService.create(user: user, company: company, title: title, body: body,
                                   link: link, category: "check_in", event: event)
        CheckInMailer.notice(user, company, title, body, link).deliver_later if email
      end.size
    end

    def ask_to_confirm(check_in, title:, event:)
      deliver(report_users(check_in), company: check_in.company, title: title, link: link(check_in), event: event,
              body: "Read the notes, then confirm them or say what isn't right.")
    end

    def link(check_in)        = "/#{check_in.company.slug}/check_ins/#{check_in.id}"
    def team_link(company)    = "/#{company.slug}/check_ins/team"
    def tracker_link(company) = "/#{company.slug}/check_ins/tracker"

    def active?(membership) = membership.active? && !membership.deleted?

    def without_report(users, check_in)
      users.compact.uniq(&:id).reject { |u| u.id == check_in.report_membership.user_id }
    end
  end
end
