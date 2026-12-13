module SelfAssessments
  # Daily (SelfAssessmentRemindersJob). Reminds employees who haven't submitted,
  # REMIND_DAYS_BEFORE days before and on self_assessment_due_on. Running it
  # twice on the same day sends nothing new.
  class ReminderService
    REMIND_DAYS_BEFORE = 3

    def self.call(today: Date.current)
      new(today).call
    end

    def initialize(today)
      @today = today
      @sent  = 0
    end

    def call
      due_dates = [@today, @today + REMIND_DAYS_BEFORE]
      ReviewCycle.kept.where(status: "open", self_assessment_due_on: due_dates).includes(:company).find_each do |cycle|
        next unless cycle.company&.active?
        pending_for(cycle).each { |sa| remind(sa) }
      end
      Result.success(@sent)
    end

    private

    def pending_for(cycle)
      cycle.self_assessments.pending
           .joins(employee_profile: :company_membership)
           .where(company_memberships: { status: "active", deleted_at: nil })
           .includes(:company, :review_cycle, employee_profile: { company_membership: :user })
    end

    def remind(sa)
      user = sa.employee_profile.user
      return unless user
      link = Notifier.employee_link(sa)
      return if Notification.where(user: user, event: "self_assessment_reminder", link: link)
                            .where(created_at: @today.all_day).exists?

      due = Notifier.date(sa.due_on)
      Notifier.deliver(user: user, company: sa.company,
                       title: "Reminder: your self-assessment is due #{due}",
                       body:  "Your #{sa.review_cycle.name} self-assessment is due #{due}.",
                       link:  link, event: "self_assessment_reminder")
      SelfAssessmentMailer.reminder(user, sa).deliver_later
      @sent += 1
    rescue => e
      Rails.logger.error("[self_assessments] reminder failed for #{sa.id}: #{e.class}")
    end
  end
end
