# Daily: opens and closes monthly check-ins and sends their reminders
# (see CheckIns::ReminderService).
class CheckInRemindersJob < ApplicationJob
  queue_as :scheduler

  def perform
    result = CheckIns::ReminderService.call
    Rails.logger.info("[check_ins] sent #{result.value} message(s)")
  end
end
