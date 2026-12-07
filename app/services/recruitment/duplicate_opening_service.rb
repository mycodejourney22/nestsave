module Recruitment
  # Copies every field except slug, status, dates and applications into a new draft.
  class DuplicateOpeningService
    SKIP = %w[id slug status opened_at closed_at created_at updated_at deleted_at created_by updated_by].freeze

    def self.call(opening:, user:)
      copy = JobOpening.new(opening.attributes.except(*SKIP))
      copy.title      = "#{opening.title} (copy)".truncate(120)
      copy.status     = :draft
      copy.created_by = user.id
      copy.updated_by = user.id
      copy.slug       = JobOpening.unique_slug_for(opening.company, copy.title)
      copy.studio_ids = opening.studio_ids
      copy.save!
      Result.success(copy)
    rescue ActiveRecord::RecordInvalid => e
      Result.failure(e.record.errors.full_messages.to_sentence)
    end
  end
end
