module Recruitment
  # Takes the role off the careers page. Applications are untouched.
  class CloseOpeningService
    def self.call(opening:, user:)
      return Result.failure("Only open roles can be closed.") unless opening.open?

      opening.update!(status: :closed, closed_at: Time.current, updated_by: user.id)
      Result.success(opening)
    rescue ActiveRecord::RecordInvalid => e
      Result.failure(e.record.errors.full_messages.to_sentence)
    end
  end
end
