module Probations
  # The employee's start date changed. While nothing has been submitted or
  # extended, move the probation and its review dates to match. Otherwise leave
  # everything alone: the probation page warns HR about the mismatch.
  class RescheduleService
    def self.call(profile:, today: Date.current)
      new(profile, today).call
    end

    def initialize(profile, today)
      @profile = profile
      @today   = today
    end

    def call
      probation = @profile.open_probation
      return Result.success(nil) unless probation

      starts_on = @profile.employment_start_date
      return Result.success(probation) if starts_on.nil? || starts_on == probation.starts_on
      if probation.reviews.any? { |r| r.submitted? || r.draft? } || probation.extensions.any?
        return Result.failure("Reviews already started: dates left unchanged")
      end

      ActiveRecord::Base.transaction do
        ends_on = Probation.default_ends_on(starts_on)
        probation.update!(starts_on: starts_on, original_ends_on: ends_on, ends_on: ends_on)
        probation.reviews.each do |review|
          due_on = starts_on + review.month_number.months
          review.update!(due_on: due_on, status: ProbationReview.status_for(due_on, @today))
        end
        # Reminders already sent were for the old dates.
        probation.reminders.delete_all
      end
      Result.success(probation)
    rescue => e
      Rails.logger.error("[probations] reschedule failed for profile #{@profile.id}: #{e.message}")
      Result.failure(e.message)
    end
  end
end
