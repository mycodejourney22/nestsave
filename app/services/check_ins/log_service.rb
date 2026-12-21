module CheckIns
  # The manager records a check-in: due or missed -> logged. A missed one can be
  # logged for 7 days after the month ends, and keeps a "Logged late" label.
  class LogService
    include SaveNotes

    def self.call(check_in:, user:, params:) = new(check_in, user, params).call

    def initialize(check_in, user, params)
      @check_in = check_in
      @user     = user
      @params   = params
    end

    def call
      @check_in.with_lock do
        next Result.failure("You can't log this check-in") unless CheckInPolicy.new(@user, @check_in).log?
        assign_notes(@check_in, @params)
        @check_in.assign_attributes(status: "logged", logged_at: Time.current, logged_by: @user.id)
        next restore_status(@check_in.errors.full_messages.to_sentence) unless @check_in.save
        Result.success(@check_in)
      end.tap { |result| tell_report if result.success? }
    end

    private

    # Keeps what was typed for the form, but not the status that didn't save.
    def restore_status(error)
      @check_in.restore_attributes(%w[status logged_at logged_by])
      Result.failure(error)
    end

    def tell_report
      Notifier.ask_to_confirm(@check_in, event: "check_in_logged",
        title: "#{@check_in.manager_name} logged your #{@check_in.month_name} check-in. Please confirm it.")
    end
  end
end
