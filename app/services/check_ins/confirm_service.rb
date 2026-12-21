module CheckIns
  # The report confirms a logged check-in. This also settles a dispute.
  class ConfirmService
    def self.call(check_in:, user:)
      check_in.with_lock do
        next Result.failure("You can't confirm this check-in") unless CheckInPolicy.new(user, check_in).confirm?
        check_in.update!(status: "confirmed", confirmed_at: Time.current, disputed_at: nil, dispute_note: nil)
        Result.success(check_in)
      end
    end
  end
end
