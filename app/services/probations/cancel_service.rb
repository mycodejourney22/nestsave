module Probations
  # Ends an open probation without an outcome (e.g. wrong start date, or the
  # employee left). Unfinished reviews are skipped and reminders stop.
  class CancelService
    def self.call(probation:, user:, reason:)
      new(probation, user, reason).call
    end

    # Called when a membership becomes `left` or an invite is cancelled.
    def self.call_for_departure(membership:)
      profile = EmployeeProfile.find_by(company_membership_id: membership.id)
      return Result.success(nil) unless profile

      reason = membership.deleted? ? "Invitation cancelled" : "Left the company"
      Probation.open.where(employee_profile_id: profile.id).find_each do |probation|
        new(probation, nil, reason).cancel!
      end
      Result.success(nil)
    rescue => e
      Rails.logger.error("[probations] cancel on departure failed for membership #{membership.id}: #{e.message}")
      Result.failure(e.message)
    end

    def initialize(probation, user, reason)
      @probation = probation
      @user      = user
      @reason    = reason.to_s.strip
    end

    def call
      if (error = HRGuard.error_for(@user, @probation))
        return Result.failure(error)
      end
      return Result.failure("This probation has already ended") unless @probation.open?
      return Result.failure("Give a reason for cancelling") if @reason.blank?

      cancel!
      Result.success(@probation)
    rescue => e
      Result.failure(e.message)
    end

    def cancel!
      ActiveRecord::Base.transaction do
        @probation.lock!
        @probation.reviews.select(&:unfinished?).each { |r| r.update!(status: "skipped") }
        @probation.update!(status: "cancelled", decided_by: @user&.id, decided_at: Time.current,
                           decision_note: @reason)
      end
    end
  end
end
