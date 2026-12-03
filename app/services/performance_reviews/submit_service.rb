module PerformanceReviews
  class SubmitService
    def self.call(review:, user:)
      new(review, user).call
    end

    def initialize(review, user)
      @review = review
      @user   = user
    end

    def call
      return Result.failure("This review can no longer be submitted") unless @review.editable?

      @review.recalculate_overall_score!
      unless @review.valid?(:submit)
        return Result.failure(@review.errors.full_messages.to_sentence)
      end

      ActiveRecord::Base.transaction do
        @review.assign_attributes(status: "submitted", submitted_at: Time.current,
                                  reviewer_id: @user.id, reopen_note: nil)
        @review.save!(context: :submit)
      end
      notify_hr
      Result.success(@review)
    rescue => e
      Result.failure(e.message)
    end

    private

    def notify_hr
      except = [@user.id, @review.employee_profile.user&.id]
      Notifier.hr_memberships(@review.company, except_user_ids: except).each do |m|
        Notifier.deliver(user: m.user, company: @review.company,
                         title: "Performance review awaiting sign-off",
                         body:  "#{@review.full_name || 'A review'} (#{@review.review_cycle.name}) was submitted by #{@user.full_name}",
                         link:  Notifier.review_link(@review), event: "review_submitted")
        PerformanceReviewMailer.review_submitted(m.user, @review).deliver_later
      end
    end
  end
end
