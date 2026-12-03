module Recruitment
  # Soft delete, only when the opening has never had an application.
  class DeleteOpeningService
    HAS_APPLICANTS = "This opening has applicants. Close it instead so their history is kept.".freeze

    def self.call(opening:, user:)
      return Result.failure(HAS_APPLICANTS) if JobApplication.where(job_opening_id: opening.id).exists?

      opening.update_columns(deleted_at: Time.current, updated_by: user.id, updated_at: Time.current)
      Result.success(opening)
    end
  end
end
