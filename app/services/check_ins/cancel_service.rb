module CheckIns
  # HR or a super admin cancels a due check-in, e.g. for long leave. Cancelled
  # ones count as neither done nor missed.
  class CancelService
    def self.call(check_in:, user:, reason:)
      reason = reason.to_s.strip
      check_in.with_lock do
        next Result.failure("You can't cancel this check-in") unless CheckInPolicy.new(user, check_in).cancel?
        next Result.failure("Give a reason for cancelling") if reason.blank?
        check_in.update!(status: "cancelled", cancelled_reason: reason)
        Result.success(check_in)
      end
    end

    # Called when a membership becomes `left` or is removed.
    def self.call_for_departure(membership:)
      CheckIn.kept.due.where(report_membership_id: membership.id).find_each do |check_in|
        check_in.with_lock { check_in.update!(status: "cancelled", cancelled_reason: "Left the company") if check_in.due? }
      end
      Result.success(nil)
    rescue => e
      Rails.logger.error("[check_ins] cancel on departure failed for membership #{membership.id}: #{e.message}")
      Result.failure(e.message)
    end
  end
end
