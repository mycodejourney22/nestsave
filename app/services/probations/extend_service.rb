module Probations
  # HR extends an open probation by 1, 2 or 3 months (3 months in total at most).
  # Adds one review per extra month, the last one final, and records the history.
  class ExtendService
    def self.call(probation:, user:, months:, reason:, today: Date.current)
      new(probation, user, months, reason, today).call
    end

    def initialize(probation, user, months, reason, today)
      @probation = probation
      @user      = user
      @months    = Integer(months.to_s, exception: false)
      @reason    = reason.to_s.strip
      @today     = today
    end

    def call
      if (error = HRGuard.error_for(@user, @probation))
        return Result.failure(error)
      end
      return Result.failure("This probation has already ended") unless @probation.open?
      return Result.failure("Choose 1, 2 or 3 months") unless Probation::EXTENSION_OPTIONS.include?(@months)
      if @months > @probation.months_left_to_extend
        return Result.failure(cap_message)
      end
      return Result.failure("Give a reason for the extension") if @reason.blank?

      ActiveRecord::Base.transaction do
        @probation.lock!
        previous = @probation.ends_on
        new_end  = previous + @months.months

        @probation.extensions.create!(company_id: @probation.company_id, months: @months,
                                      previous_ends_on: previous, new_ends_on: new_end,
                                      reason: @reason, extended_by: @user.id)

        # An unfinished final review becomes a regular one; a submitted one stays as it is.
        @probation.reviews.select { |r| r.final? && r.unfinished? }.each { |r| r.update!(final: false) }

        last = @probation.reviews.map(&:month_number).max
        (1..@months).each do |i|
          StartService.build_review(@probation, last + i, final: i == @months, today: @today)
        end

        @probation.update!(ends_on: new_end, status: "extended")
      end
      @probation.reviews.reset
      notify_reviewer
      Result.success(@probation)
    rescue => e
      Result.failure(e.message)
    end

    private

    def cap_message
      left = @probation.months_left_to_extend
      return "This probation has already been extended by the maximum #{Probation::MAX_TOTAL_EXTENSION_MONTHS} months" if left <= 0
      "You can extend by #{left} more #{'month'.pluralize(left)} at most (#{Probation::MAX_TOTAL_EXTENSION_MONTHS} in total)"
    end

    def notify_reviewer
      next_review = @probation.next_unfinished_review
      body = "#{@probation.full_name}'s probation was extended to #{Notifier.date(@probation.ends_on)}."
      body += " Next review due #{Notifier.date(next_review.due_on)}." if next_review
      Notifier.deliver_all(users: Notifier.reviewers_for(@probation, except_user_ids: [@user.id]),
                           company: @probation.company,
                           title: "Probation extended: #{@probation.full_name}", body: body,
                           link: next_review ? Notifier.edit_link(next_review) : Notifier.manager_index_link(@probation.company),
                           event: "probation_extended")
    end
  end
end
