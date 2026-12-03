module Recruitment
  # Closed → open. Keeps opened_at; the closing date must be blank or in the future.
  class ReopenOpeningService
    def self.call(opening:, user:)
      return Result.failure("Only closed roles can be reopened.") unless opening.closed?

      opening.assign_attributes(status: :open, closed_at: nil, updated_by: user.id)
      if opening.save(context: :publish)
        Result.success(opening)
      else
        messages = opening.errors.full_messages
        opening.restore_attributes
        Result.failure(messages.to_sentence)
      end
    end
  end
end
