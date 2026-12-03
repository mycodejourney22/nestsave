module PerformanceReviews
  class SignOffService
    def self.call(review:, user:)
      new(review, user).call
    end

    def initialize(review, user)
      @review = review
      @user   = user
    end

    def call
      membership = CompanyMembership.effective_for(@user, @review.company)
      return Result.failure("Only HR can sign off reviews") unless membership&.hr_or_above?
      return Result.failure("You can't sign off your own review") if own_review?
      return Result.failure("Only submitted reviews can be signed off") unless @review.submitted?

      ActiveRecord::Base.transaction do
        @review.update!(status: "signed_off", signed_off_by: @user.id, signed_off_at: Time.current)
      end
      Result.success(@review)
    rescue => e
      Result.failure(e.message)
    end

    private

    def own_review?
      @review.employee_profile.company_membership.user_id == @user.id
    end
  end
end
