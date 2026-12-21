module CheckIns
  # The report says a logged check-in didn't happen or isn't right. It stays
  # logged but doesn't count as done until they confirm it.
  class DisputeService
    def self.call(check_in:, user:, note:)
      note   = note.to_s.strip
      result = check_in.with_lock do
        next Result.failure("You can't change this check-in") unless CheckInPolicy.new(user, check_in).dispute?
        next Result.failure("Say what isn't right") if note.blank?
        next Result.failure("Keep the note under #{CheckIn::MAX_NOTE} characters") if note.length > CheckIn::MAX_NOTE
        check_in.update!(disputed_at: Time.current, dispute_note: note)
        Result.success(check_in)
      end
      return result if result.failure?

      Notifier.deliver(Notifier.manager_and_owner(check_in), company: check_in.company, event: "check_in_disputed",
                       title: "#{check_in.report_name} says the #{check_in.month_name} check-in isn't right.",
                       body: note, link: Notifier.link(check_in))
      result
    end
  end
end
