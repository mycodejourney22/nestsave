module Recruitment
  # Draft → open. On failure the opening carries the errors and Result#error
  # lists the missing fields, so the form can show them.
  class PublishOpeningService
    def self.call(opening:, user:) = new(opening, user).call

    def initialize(opening, user)
      @opening = opening
      @user    = user
    end

    def call
      return Result.failure(["This opening is not a draft."]) unless @opening.draft?

      @opening.assign_attributes(status: :open, opened_at: @opening.opened_at || Time.current,
                                 closed_at: nil, updated_by: @user.id)
      if @opening.save(context: :publish)
        Result.success(@opening)
      else
        messages = @opening.errors.full_messages
        @opening.status = :draft
        @opening.opened_at = nil
        Result.failure(messages)
      end
    end
  end
end
