module CheckIns
  # The manager changes a logged check-in, until 7 days after it's confirmed.
  # Changing anything the report can see clears their confirmation. A dispute
  # stays until the report confirms: an edit alone doesn't settle it.
  class EditService
    include SaveNotes

    def self.call(check_in:, user:, params:) = new(check_in, user, params).call

    def initialize(check_in, user, params)
      @check_in = check_in
      @user     = user
      @params   = params
    end

    def call
      ask_again = false
      result = @check_in.with_lock do
        next Result.failure("You can't edit this check-in") unless CheckInPolicy.new(@user, @check_in).update?
        assign_notes(@check_in, @params)
        if (@check_in.changed & CheckIn::SHARED_FIELDS).any?
          ask_again = @check_in.confirmed? || @check_in.disputed?
          @check_in.assign_attributes(status: "logged", confirmed_at: nil)
        end
        next Result.success(@check_in) if @check_in.save
        @check_in.restore_attributes(%w[status confirmed_at])
        Result.failure(@check_in.errors.full_messages.to_sentence)
      end
      tell_report if ask_again && result.success?
      result
    end

    private

    def tell_report
      Notifier.ask_to_confirm(@check_in, event: "check_in_updated",
        title: "#{@check_in.manager_name} changed your #{@check_in.month_name} check-in. Please confirm it.")
    end
  end
end
