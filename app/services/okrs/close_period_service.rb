module Okrs
  # Super admin closes a period. Its objectives keep their final progress and
  # become read-only.
  class ClosePeriodService
    def self.call(period:, user:)
      new(period, user).call
    end

    def initialize(period, user)
      @period = period
      @user   = user
    end

    def call
      return Result.failure("Only the super admin can close a period") unless OkrPeriodPolicy.new(@user, @period).close?
      @period.update!(status: "closed", closed_at: Time.current)
      Result.success(@period)
    rescue => e
      Result.failure(e.message)
    end
  end
end
