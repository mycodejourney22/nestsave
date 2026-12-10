module Probations
  # HR records the outcome: confirmed or not confirmed. Unfinished reviews are
  # skipped. Nothing else changes: no deactivation, role, pay or status change.
  class DecideService
    OUTCOMES = %w[confirmed not_confirmed].freeze

    def self.call(probation:, user:, outcome:, note: nil, without_final_review: false)
      new(probation, user, outcome, note, without_final_review).call
    end

    def initialize(probation, user, outcome, note, without_final_review)
      @probation     = probation
      @user          = user
      @outcome       = outcome.to_s
      @note          = note.to_s.strip
      @without_final = ActiveModel::Type::Boolean.new.cast(without_final_review) || false
    end

    def call
      if (error = HRGuard.error_for(@user, @probation))
        return Result.failure(error)
      end
      return Result.failure("This probation has already ended") unless @probation.open?
      return Result.failure("Choose an outcome") unless OUTCOMES.include?(@outcome)
      if @outcome == "not_confirmed" && @note.blank?
        return Result.failure("Add a note explaining why they weren't confirmed")
      end
      final_done = @probation.final_review&.submitted?
      if @outcome == "confirmed" && !final_done && !@without_final
        return Result.failure("The final review hasn't been submitted. Tick \"Confirm without a final review\" to confirm anyway.")
      end

      ActiveRecord::Base.transaction do
        @probation.lock!
        @probation.reviews.select(&:unfinished?).each { |r| r.update!(status: "skipped") }
        @probation.update!(status: @outcome, decided_by: @user.id, decided_at: Time.current,
                           decision_note: @note.presence,
                           confirmed_without_final_review: @outcome == "confirmed" && !final_done)
      end
      notify_reviewer
      Result.success(@probation)
    rescue => e
      Result.failure(e.message)
    end

    private

    def notify_reviewer
      outcome = @outcome == "confirmed" ? "confirmed" : "not confirmed"
      Notifier.deliver_all(users: Notifier.reviewers_for(@probation, except_user_ids: [@user.id]),
                           company: @probation.company,
                           title: "Probation outcome: #{@probation.full_name}",
                           body:  "HR recorded #{@probation.full_name}'s probation as #{outcome}. No more reviews are needed.",
                           link:  Notifier.manager_index_link(@probation.company), event: "probation_decided")
    end
  end
end
