module Probations
  # HR nudges whoever is expected to write an unfinished review ("Send reminder").
  class RemindService
    def self.call(review:, user:)
      new(review, user).call
    end

    def initialize(review, user)
      @review = review
      @user   = user
    end

    def call
      if (error = HRGuard.error_for(@user, @review.probation))
        return Result.failure(error)
      end
      return Result.failure("This review is already complete") unless @review.unfinished? && @review.probation.open?

      recipients = Notifier.reviewers_for(@review, except_user_ids: [@user.id])
      return Result.failure("No reviewer to remind") if recipients.empty?

      Notifier.deliver_all(users: recipients, company: @review.company,
                           title: "Reminder: probation review due #{Notifier.date(@review.due_on)}",
                           body:  "#{@review.full_name}, #{@review.label.downcase}",
                           link:  Notifier.edit_link(@review), event: "probation_review_reminder")
      Result.success(recipients.size)
    rescue => e
      Result.failure(e.message)
    end
  end
end
