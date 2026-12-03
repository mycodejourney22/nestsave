module PerformanceReviews
  # HR nudges whoever is expected to write an incomplete review.
  class RemindService
    def self.call(review:, user:)
      new(review, user).call
    end

    def initialize(review, user)
      @review = review
      @user   = user
    end

    def call
      return Result.failure("This review is already complete") unless @review.editable?

      recipients = Notifier.reviewers_for(@review, except_user_ids: [@user.id])
      recipients.reject! { |u| u.id == @review.employee_profile.user&.id }
      return Result.failure("No reviewer to remind") if recipients.empty?

      due = @review.review_cycle.manager_due_on.strftime("%-d %b %Y")
      recipients.each do |recipient|
        Notifier.deliver(user: recipient, company: @review.company,
                         title: "Reminder: performance review due #{due}",
                         body:  "#{@review.full_name || 'A review'} still needs to be completed",
                         link:  Notifier.edit_link(@review), event: "review_reminder")
        PerformanceReviewMailer.reminder(recipient, @review).deliver_later
      end
      Result.success(recipients.size)
    rescue => e
      Result.failure(e.message)
    end
  end
end
