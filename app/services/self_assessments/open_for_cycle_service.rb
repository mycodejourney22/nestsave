module SelfAssessments
  # HR opens self-assessments on a cycle that's ALREADY open: one opened before
  # self-assessments existed, or to add staff who joined after it opened.
  #
  # Sets the self-assessment deadline, creates a self-assessment for every
  # active employee who doesn't have one and notifies only them. The managers'
  # performance reviews are never touched, so nothing they've written or
  # submitted changes and nobody is asked to redo a review.
  class OpenForCycleService
    # manager_due_on is optional: HR may push the managers' deadline back so
    # the self-assessments can come first. Changing it reopens nothing.
    def self.call(cycle:, user:, due_on:, manager_due_on: nil, today: Date.current)
      new(cycle, user, due_on, manager_due_on, today).call
    end

    def initialize(cycle, user, due_on, manager_due_on, today)
      @cycle          = cycle
      @user           = user
      @due_on         = due_on
      @manager_due_on = manager_due_on
      @today          = today
    end

    def call
      membership = CompanyMembership.effective_for(@user, @cycle.company)
      return Result.failure("Only HR can open self-assessments") unless membership&.hr_or_above?
      return Result.failure("The cycle must be open. Open it first, or use a new cycle.") unless @cycle.open?

      due = parse_date(@due_on)
      return Result.failure("Choose a deadline for the self-assessments") unless due
      return Result.failure("The self-assessment deadline can't be in the past") if due < @today
      manager_due = @manager_due_on.present? ? parse_date(@manager_due_on) : @cycle.manager_due_on
      return Result.failure("Choose a valid managers' deadline") unless manager_due

      opener  = OpenService.new(@cycle)
      created = ActiveRecord::Base.transaction do
        @cycle.update!(self_assessment_due_on: due, manager_due_on: manager_due)
        opener.create_missing!
      end
      opener.notify(created)
      Result.success(created.size)
    rescue ActiveRecord::RecordInvalid => e
      Result.failure(e.record.errors.full_messages.to_sentence)
    end

    private

    def parse_date(value)
      return value if value.is_a?(Date)
      Date.iso8601(value.to_s)
    rescue Date::Error
      nil
    end
  end
end
