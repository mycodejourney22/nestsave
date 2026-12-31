module Leave
  class OverrideBalanceService
    def self.call(balance:, new_remaining:, admin:, reason: nil)
      new(balance, new_remaining, admin, reason).call
    end

    def initialize(balance, new_remaining, admin, reason)
      @balance       = balance
      @new_remaining = new_remaining.to_d
      @admin         = admin
      @reason        = reason
    end

    def call
      earned = @balance.earned_days
      @balance.update!(
        accrued_days:  earned,
        override_days: @new_remaining + @balance.used_days - earned,
        overridden_by: @admin.id,
        overridden_at: Time.current
      )
      Result.success(@balance)
    rescue => e
      Result.failure(e.message)
    end
  end
end
