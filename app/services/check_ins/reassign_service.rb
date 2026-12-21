module CheckIns
  # Moves this month's `due` check-ins to each person's current manager and
  # tells the new one. Logged ones stay with whoever held them.
  class ReassignService
    def self.call(company:, today: Date.current)
      new(company, today).call
    end

    def initialize(company, today)
      @company = company
      @today   = today
    end

    def call
      lines = ReportingLines.new(@company)
      moved = @company.check_ins.due.for_month(@today).includes(report_membership: :user).filter_map { |c| c if move(c, lines) }
      moved.group_by(&:manager_membership_id).each_value { |list| tell_manager(list) }
      Result.success(moved.size)
    end

    private

    def move(check_in, lines)
      report_id = check_in.report_membership_id
      return false unless lines.active?(report_id) # suspended: leave it as it is

      check_in.with_lock do
        next false unless check_in.due?
        if lines.owner?(report_id)
          check_in.update!(status: "cancelled", cancelled_reason: "Now at the top of the organogram, so reports to nobody")
          next false
        end
        manager_id = lines.manager_id(report_id)
        next false if manager_id.nil? || manager_id == check_in.manager_membership_id
        check_in.update!(manager_membership_id: manager_id)
        true
      end
    end

    def tell_manager(check_ins)
      check_ins = CheckInReminder.claim(check_ins, kind: "reassigned", on: @today)
      return if check_ins.empty?
      names = check_ins.map(&:report_name).sort.to_sentence
      Notifier.deliver(Notifier.manager_users(check_ins.first), company: @company, event: "check_in_reassigned",
                       title: "You now hold the #{check_ins.first.month_name} check-in with #{names}.",
                       body: "You're now their manager in NestSave.", link: Notifier.team_link(@company))
    end
  end
end
