module CheckIns
  # Daily (CheckInRemindersJob). For every active company with check-ins on:
  # closes last month, opens this one, moves check-ins whose manager changed,
  # then sends what's due:
  #
  #   opened                        -> manager            (one message listing names)
  #   reminder day, still due       -> manager            (one message listing names)
  #   3 days before month end       -> manager            (one per check-in)
  #   missed                        -> manager and owner  (one per check-in)
  #   unconfirmed for 5 days        -> report             (in-app only)
  #   last month's report           -> every super admin  (once a month)
  #
  # Each is logged in check_in_reminders, so a second run sends nothing new. If
  # the job doesn't run one day, the message goes out on the next run.
  class ReminderService
    LAST_DAYS = 3

    def self.call(today: Date.current) = new(today).call

    def initialize(today)
      @today = today
      @month = today.beginning_of_month
      @sent  = 0
    end

    def call
      Company.active.find_each do |company|
        run(company)
      rescue => e
        Rails.logger.error("[check_ins] reminders failed for company #{company.id}: #{e.message}")
      end
      Result.success(@sent)
    end

    private

    def run(company)
      @company = company
      MonthEndService.call(company: company, today: @today)
      return unless company.check_ins_enabled?

      # Runs daily for people who join early in the month. From the 15th,
      # nobody new is given a check-in for this month.
      OpenMonthService.call(company: company, month: @month) if @today.day < OpenMonthService::CUTOFF_DAY
      ReassignService.call(company: company, today: @today)

      remind_managers
      report_missed
      ask_to_confirm
      send_monthly_report
    end

    def remind_managers
      due    = check_ins.due.where(month: @month).to_a
      fresh  = due.reject { |c| sent?(c, "opened") || sent?(c, "reassigned") }
      others = due - fresh
      each_manager(fresh, "opened") do |list, names|
        send_to_manager(list, event: "check_in_opened",
          title: "You have #{list.size} #{'check-in'.pluralize(list.size)} to hold in #{month_name(@month)}: #{names}.")
      end

      # Anyone told about it today isn't reminded until tomorrow.
      others.reject! { |c| c.reminders.any? { |r| r.sent_on == @today } }
      if @today >= @month.end_of_month - LAST_DAYS
        CheckInReminder.claim(others.reject { |c| sent?(c, "last_days") }, kind: "last_days", on: @today).each do |c|
          deliver(Notifier.manager_users(c), title: "Last #{LAST_DAYS} days to hold your #{c.month_name} check-in with #{c.report_name}.",
                  link: manager_link(c, Notifier.link(c)), event: "check_in_reminder")
        end
      elsif @today.day >= @company.check_in_reminder_day
        each_manager(others.reject { |c| sent?(c, "reminder") }, "reminder") do |list, names|
          send_to_manager(list, event: "check_in_reminder",
            title: "#{list.size} #{'check-in'.pluralize(list.size)} still to hold this month: #{names}.")
        end
      end
    end

    def report_missed
      # Only while it can still be logged late, in case the job was down on the 1st.
      return if @today >= @month + CheckIn::GRACE_DAYS
      list = check_ins.missed.where(month: @month.prev_month).to_a.reject { |c| sent?(c, "missed") }
      CheckInReminder.claim(list, kind: "missed", on: @today).each do |c|
        deliver(Notifier.manager_and_owner(c), title: "Missed: #{c.manager_name} and #{c.report_name}, #{c.month_name}.",
                body: "If it was held, the manager can still log it until #{c.last_held_on.strftime('%-d %B')}.",
                link: Notifier.link(c), event: "check_in_missed")
      end
    end

    def ask_to_confirm
      list = check_ins.logged.where(disputed_at: nil, logged_at: ..(@today - CheckIn::CONFIRM_AFTER_DAYS).end_of_day)
                      .to_a.reject { |c| sent?(c, "unconfirmed") }
      CheckInReminder.claim(list, kind: "unconfirmed", on: @today).each do |c|
        deliver(Notifier.report_users(c), title: "Please confirm your #{c.month_name} check-in with #{c.manager_name}.",
                link: Notifier.link(c), event: "check_in_unconfirmed", email: false)
      end
    end

    def send_monthly_report
      month = @month.prev_month
      total = Stats.new(@company, months: [month]).month(month)
      return if total.total.zero?
      # Dated the 1st whichever day it goes out, so there's one a month.
      return unless CheckInReminder.claim_company(@company, kind: "monthly_report", on: @month)

      rows  = CheckIn.kept.where(company_id: @company.id, month: month)
                     .includes(manager_membership: :user, report_membership: :user)
      title = "#{month_name(month)}: #{total.done} of #{total.total} check-ins held (#{total.rate}%), #{total.confirmed} confirmed."
      body  = "Missed: #{pairs(rows.missed)}. Disputed: #{pairs(rows.disputed)}."
      deliver(Notifier.super_admin_users(@company), title: title, body: body,
              link: Notifier.tracker_link(@company), event: "check_in_monthly_report")
    end

    # Suspended and departed reports are skipped.
    def check_ins
      CheckIn.kept.where(company_id: @company.id)
             .joins(:report_membership).where(company_memberships: { status: "active", deleted_at: nil })
             .includes(:company, :reminders, manager_membership: :user, report_membership: :user)
    end

    def sent?(check_in, kind) = check_in.reminders.any? { |r| r.kind == kind }

    # One group per manager. When HR stands in for a missing manager, HR people
    # who are themselves a report get a group without their own check-in.
    def each_manager(list, kind)
      CheckInReminder.claim(list, kind: kind, on: @today)
                     .group_by { |c| [c.manager_membership_id, Notifier.manager_users(c).map(&:id).sort] }
                     .each_value { |group| yield group, group.map(&:report_name).sort.to_sentence }
    end

    def send_to_manager(list, title:, event:)
      deliver(Notifier.manager_users(list.first), title: title, event: event,
              link: manager_link(list.first, Notifier.team_link(@company)))
    end

    # HR can't log someone else's check-in, so send them to the tracker.
    def manager_link(check_in, link)
      Notifier.active?(check_in.manager_membership) ? link : Notifier.tracker_link(@company)
    end

    def deliver(users, **message)
      @sent += Notifier.deliver(users, company: @company, **message)
    end

    def pairs(rows)
      rows.map { |c| "#{c.manager_name} and #{c.report_name}" }.sort.join("; ").presence || "none"
    end

    def month_name(date) = date.strftime("%B")
  end
end
