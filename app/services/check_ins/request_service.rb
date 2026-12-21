module CheckIns
  # Someone asks their manager for a check-in, at most once every 7 days. Only
  # a notification: its notifiable is the person who asked.
  class RequestService
    EVERY = 7.days

    def self.last_asked_at(membership)
      Notification.where(event: "check_in_requested", notifiable_type: "CompanyMembership", notifiable_id: membership.id)
                  .maximum(:created_at)
    end

    def self.call(membership:, user:)
      company = membership.company
      return Result.failure("You can't ask for a check-in") unless CheckInPolicy.new(user, company).request_one?

      lines = ReportingLines.new(company)
      return Result.failure("You don't report to anyone") if lines.owner?(membership.id)
      manager = CompanyMembership.active.find_by(id: lines.manager_id(membership.id))
      users   = (manager ? [manager.user] : Notifier.hr_users(company)).compact.reject { |u| u.id == user.id }
      return Result.failure("There's nobody to ask yet. Speak to HR.") if users.empty?

      title = "#{membership.display_name} asked for a check-in."
      link  = manager ? Notifier.team_link(company) : Notifier.tracker_link(company)
      sent  = CompanyMembership.transaction do
        CompanyMembership.lock.find(membership.id) # two clicks at once send one request
        asked = last_asked_at(membership)
        next false if asked && asked > EVERY.ago
        users.each do |u|
          NotificationService.create(user: u, company: company, title: title, link: link, category: "check_in",
                                     event: "check_in_requested", notifiable: membership)
        end
        true
      end
      return Result.failure("You've already asked in the last 7 days") unless sent

      users.each { |u| CheckInMailer.notice(u, company, title, nil, link).deliver_later }
      Result.success(manager)
    end
  end
end
