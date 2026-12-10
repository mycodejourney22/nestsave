# Daily: probation review and decision reminders (see Probations::ReminderService).
class ProbationRemindersJob < ApplicationJob
  queue_as :scheduler

  def perform
    result = Probations::ReminderService.call
    Rails.logger.info("[probations] sent #{result.value} reminder(s)")
  end
end
