module PerformanceReviews
  # HR sends a submitted review back to the reviewer as a draft.
  class ReopenService
    def self.call(review:, user:, note:)
      new(review, user, note).call
    end

    def initialize(review, user, note)
      @review = review
      @user   = user
      @note   = note.to_s.strip
    end

    def call
      membership = CompanyMembership.effective_for(@user, @review.company)
      return Result.failure("Only HR can reopen reviews") unless membership&.hr_or_above?
      return Result.failure("You can't reopen your own review") if @review.employee_profile.company_membership.user_id == @user.id
      return Result.failure("Only submitted reviews can be reopened") unless @review.submitted?
      return Result.failure("The review cycle is closed") unless @review.review_cycle.open?
      return Result.failure("Add a note for the reviewer") if @note.blank?

      ActiveRecord::Base.transaction do
        @review.update!(status: "draft", submitted_at: nil, reopen_note: @note)
      end
      notify_reviewer
      Result.success(@review)
    rescue => e
      Result.failure(e.message)
    end

    private

    def notify_reviewer
      recipient = @review.reviewer
      # Never notify the reviewed employee, even if data is odd.
      return if recipient.nil? || recipient.id == @review.employee_profile.user&.id
      Notifier.deliver(user: recipient, company: @review.company,
                       title: "Performance review sent back",
                       body:  "HR returned #{@review.full_name || 'a review'} to draft: #{@note.truncate(120)}",
                       link:  Notifier.edit_link(@review), event: "review_reopened")
      PerformanceReviewMailer.review_reopened(recipient, @review).deliver_later
    end
  end
end
