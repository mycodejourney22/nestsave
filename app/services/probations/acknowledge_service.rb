module Probations
  # HR marks a submitted review as read; it drops off their pending list.
  class AcknowledgeService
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
      return Result.failure("Only submitted reviews can be marked as read") unless @review.submitted?
      return Result.success(@review) if @review.hr_acknowledged_at

      @review.update!(hr_acknowledged_by: @user.id, hr_acknowledged_at: Time.current)
      Result.success(@review)
    rescue => e
      Result.failure(e.message)
    end
  end
end
