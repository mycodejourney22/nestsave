module Probations
  # Daily (ProbationRemindersJob). For every open probation in every active company:
  #
  #   window opens (due - 7 days)  -> reviewer        (once)
  #   due date, not submitted      -> reviewer        (once)
  #   overdue                      -> reviewer + HR   (day 1, then every 3 days)
  #   14 days before the end       -> HR              (once per end date)
  #   end date passed, no decision -> HR              (day 1, then every 3 days)
  #
  # Every reminder is logged in probation_reminders (unique per day), so running
  # the job twice sends nothing new. The reviewer is worked out now, not when
  # the probation started. Suspended employees are skipped, and the employee on
  # probation is never notified.
  class ReminderService
    REPEAT_EVERY_DAYS = 3

    def self.call(today: Date.current)
      new(today).call
    end

    def initialize(today)
      @today = today
      @sent  = 0
    end

    def call
      Company.active.find_each do |company|
        open_probations(company).each { |probation| remind(probation) }
      end
      Result.success(@sent)
    end

    private

    def open_probations(company)
      Probation.open.where(company_id: company.id)
               .joins(employee_profile: :company_membership)
               .where(company_memberships: { status: %w[active pending], deleted_at: nil })
               .includes(:company, :reviews, :reminders, employee_profile: { company_membership: :user })
    end

    def remind(probation)
      probation.reviews.select(&:unfinished?).each { |review| remind_review(probation, review) }
      remind_decision(probation)
    rescue => e
      Rails.logger.error("[probations] reminders failed for probation #{probation.id}: #{e.message}")
    end

    def remind_review(probation, review)
      review.update!(status: "due") if review.upcoming? && review.window_open?(@today)

      name  = probation.full_name
      month = "month #{review.month_number}"
      due   = Notifier.date(review.due_on)

      if review.window_open?(@today) && @today < review.due_on && !sent?(probation, review, "window_open")
        send_to(Notifier.reviewers_for(review), probation, review, "window_open",
                title: "Probation review due #{due}: #{name}, #{month}",
                body:  "The #{review.title.downcase} is open. Only you and HR will see it.",
                link:  ->(_) { Notifier.edit_link(review) })
      elsif @today == review.due_on && !sent?(probation, review, "due_today")
        send_to(Notifier.reviewers_for(review), probation, review, "due_today",
                title: "Probation review due today: #{name}",
                body:  "The #{review.title.downcase} is due today.",
                link:  ->(_) { Notifier.edit_link(review) })
      elsif @today > review.due_on && !sent_since?(probation, review, "review_overdue", @today - (REPEAT_EVERY_DAYS - 1))
        reviewers = Notifier.reviewers_for(review)
        hr        = Notifier.hr_users_for(review)
        reviewer_ids = reviewers.map(&:id)
        send_to(Notifier.without_employee(reviewers + hr, probation.employee_profile), probation, review, "review_overdue",
                title: "Overdue probation review: #{name}, #{month}, due #{due}",
                body:  "#{review.days_overdue(@today)} #{'day'.pluralize(review.days_overdue(@today))} overdue.",
                link:  ->(user) { reviewer_ids.include?(user.id) ? Notifier.edit_link(review) : Notifier.admin_probation_link(probation) })
      end
    end

    def remind_decision(probation)
      name = probation.full_name
      ends = Notifier.date(probation.ends_on)
      hr   = Notifier.hr_users_for(probation)
      link = ->(_) { Notifier.admin_probation_link(probation) }

      if @today > probation.ends_on
        since = [probation.ends_on + 1, @today - (REPEAT_EVERY_DAYS - 1)].max
        return if sent_since?(probation, nil, "decision_overdue", since)
        send_to(hr, probation, nil, "decision_overdue",
                title: "#{name}'s probation ended on #{ends} with no decision.",
                body:  "Confirm, extend or record that they weren't confirmed.", link: link)
      elsif @today >= probation.ends_on - Probation::DECISION_WARNING_DAYS
        return if sent_since?(probation, nil, "decision_due", probation.ends_on - Probation::DECISION_WARNING_DAYS)
        send_to(hr, probation, nil, "decision_due",
                title: "#{name}'s probation ends on #{ends}. Decide: confirm, extend or not confirmed.",
                body:  "Probation review reports are on the probation page.", link: link)
      end
    end

    def sent?(probation, review, kind)
      probation.reminders.any? { |r| r.kind == kind && r.probation_review_id == review&.id }
    end

    def sent_since?(probation, review, kind, since)
      probation.reminders.any? { |r| r.kind == kind && r.probation_review_id == review&.id && r.sent_on >= since }
    end

    # Logs the reminder first: if today's row already exists, nothing is sent.
    def send_to(users, probation, review, kind, title:, body:, link:)
      users = Notifier.without_employee(users, probation.employee_profile)
      return if users.empty?

      reminder = ProbationReminder.create!(company_id: probation.company_id, probation: probation,
                                           probation_review: review, kind: kind, sent_on: @today)
      probation.reminders.target << reminder
      event = kind.start_with?("decision") ? "probation_decision_reminder" : "probation_review_reminder"
      users.each do |user|
        Notifier.deliver_all(users: [user], company: probation.company, title: title, body: body,
                             link: link.call(user), event: event)
        @sent += 1
      end
    rescue ActiveRecord::RecordNotUnique
      nil
    end
  end
end
