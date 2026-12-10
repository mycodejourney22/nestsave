module Probations
  # Starts a probation: month 1 and month 2 reviews, then a final review at month 3.
  class StartService
    def self.call(profile:, user:, starts_on: nil, today: Date.current)
      new(profile, user, starts_on, today).call
    end

    def initialize(profile, user, starts_on, today)
      @profile   = profile
      @user      = user
      @starts_on = starts_on.presence && Date.parse(starts_on.to_s)
      @today     = today
    rescue Date::Error
      @starts_on = :invalid
    end

    def call
      return Result.failure("Enter a valid start date") if @starts_on == :invalid
      return Result.failure("Contractors don't have a probation") if @profile.employment_type == "contractor"

      membership = @profile.company_membership
      return Result.failure("#{name} has left the company") if membership.left? || membership.deleted?
      return Result.failure("#{name} is already on probation") if @profile.probations.open.exists?

      starts_on = @starts_on || @profile.employment_start_date
      return Result.failure("Set a start date first") if starts_on.nil?

      probation = nil
      ActiveRecord::Base.transaction do
        probation = Probation.create!(
          company_id:       membership.company_id,
          employee_profile: @profile,
          starts_on:        starts_on,
          original_ends_on: Probation.default_ends_on(starts_on),
          ends_on:          Probation.default_ends_on(starts_on),
          status:           "in_progress",
          created_by:       @user&.id
        )
        (1..Probation::DEFAULT_LENGTH_MONTHS).each do |n|
          Probations::StartService.build_review(probation, n, final: n == Probation::DEFAULT_LENGTH_MONTHS, today: @today)
        end
      end
      Result.success(probation)
    rescue ActiveRecord::RecordNotUnique
      Result.failure("#{name} is already on probation")
    rescue => e
      Result.failure(e.message)
    end

    def self.build_review(probation, month_number, final:, today: Date.current)
      due_on = probation.starts_on + month_number.months
      probation.reviews.create!(
        company_id:          probation.company_id,
        employee_profile_id: probation.employee_profile_id,
        month_number:        month_number,
        final:               final,
        due_on:              due_on,
        status:              ProbationReview.status_for(due_on, today)
      )
    end

    private

    def name
      @profile.company_membership&.display_name || "This employee"
    end
  end
end
