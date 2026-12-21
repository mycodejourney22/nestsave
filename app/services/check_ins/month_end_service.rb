module CheckIns
  # Closes check-ins still `due` from earlier months: missed, or cancelled when
  # the report is suspended or check-ins are turned off. ReminderService tells
  # people about the missed ones.
  class MonthEndService
    def self.call(company:, today: Date.current)
      missed = 0
      company.check_ins.due.where(month: ...today.beginning_of_month).includes(:report_membership).find_each do |check_in|
        reason = if !company.check_ins_enabled? then "Check-ins were turned off"
                 elsif !Notifier.active?(check_in.report_membership) then "Not active at the end of the month"
                 end
        check_in.with_lock do
          next unless check_in.due?
          if reason
            check_in.update!(status: "cancelled", cancelled_reason: reason)
          else
            check_in.update!(status: "missed", missed_at: Time.current)
            missed += 1
          end
        end
      end
      Result.success(missed)
    end
  end
end
