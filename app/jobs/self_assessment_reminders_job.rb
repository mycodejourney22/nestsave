# Daily: remind employees whose self-assessment is due in 3 days or today
# (see SelfAssessments::ReminderService).
class SelfAssessmentRemindersJob < ApplicationJob
  queue_as :scheduler

  def perform
    result = SelfAssessments::ReminderService.call
    Rails.logger.info("[self_assessments] sent #{result.value} reminder(s)")
  end
end
