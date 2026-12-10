module Probations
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
      if (error = HRGuard.error_for(@user, @review.probation))
        return Result.failure(error)
      end
      return Result.failure("Only submitted reviews can be reopened") unless @review.submitted?
      return Result.failure("This probation has ended") unless @review.probation.open?
      return Result.failure("Add a note for the reviewer") if @note.blank?

      ActiveRecord::Base.transaction do
        @review.update!(status: "draft", submitted_at: nil, reopen_note: @note,
                        hr_acknowledged_by: nil, hr_acknowledged_at: nil)
      end
      notify_reviewer
      Result.success(@review)
    rescue => e
      Result.failure(e.message)
    end

    private

    def notify_reviewer
      recipients = Notifier.without_employee([@review.reviewer], @review.employee_profile)
                           .reject { |u| u.id == @user.id }
      Notifier.deliver_all(users: recipients, company: @review.company,
                           title: "Probation review sent back: #{@review.full_name}",
                           body:  "HR returned the #{@review.title.downcase} to draft: #{@note.truncate(160)}",
                           link:  Notifier.edit_link(@review), event: "probation_review_reopened")
    end
  end
end
