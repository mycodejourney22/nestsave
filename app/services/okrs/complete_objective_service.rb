module Okrs
  # Owner (any super admin for company objectives) marks an objective completed
  # or cancelled. Either way it becomes read-only and keeps its progress.
  class CompleteObjectiveService
    STATUS = "completed"

    def self.call(objective:, user:)
      new(objective, user).call
    end

    def initialize(objective, user)
      @objective = objective
      @user      = user
      @status    = self.class::STATUS
    end

    def call
      policy = ObjectivePolicy.new(@user, @objective)
      allowed = @status == "completed" ? policy.complete? : policy.cancel?
      return Result.failure("You can't #{@status == 'completed' ? 'complete' : 'cancel'} this objective") unless allowed

      @objective.update!(status: @status, completed_at: Time.current)
      Result.success(@objective)
    rescue => e
      Result.failure(e.message)
    end
  end
end
