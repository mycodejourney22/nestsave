module PerformanceReviews
  # Closes a cycle. Incomplete reviews keep their status and show as incomplete.
  class CloseCycleService
    def self.call(cycle:, user:)
      new(cycle, user).call
    end

    def initialize(cycle, user)
      @cycle = cycle
      @user  = user
    end

    def call
      return Result.failure("Only open cycles can be closed") unless @cycle.open?
      ActiveRecord::Base.transaction { @cycle.update!(status: :closed) }
      Result.success(@cycle)
    rescue => e
      Result.failure(e.message)
    end
  end
end
