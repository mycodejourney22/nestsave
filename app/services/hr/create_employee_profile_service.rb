module HR
  class CreateEmployeeProfileService
    # start_probation: every new employee except contractors gets a probation
    # unless HR unticks it on the invite form (e.g. an internal transfer).
    def self.call(membership:, profile_params:, initial_salary:, current_admin:, start_probation: true)
      new(membership, profile_params, initial_salary, current_admin, start_probation).call
    end

    def initialize(membership, profile_params, initial_salary, current_admin, start_probation)
      @membership      = membership
      @profile_params  = profile_params
      @initial_salary  = initial_salary.to_d
      @current_admin   = current_admin
      @start_probation = start_probation
    end

    def call
      ActiveRecord::Base.transaction do
        profile = @membership.build_employee_profile(@profile_params)

        unless profile.save
          return Result.failure(profile.errors.full_messages.join(", "))
        end

        SalaryHistory.create!(
          employee_profile: profile,
          amount:           @initial_salary,
          currency:         "GBP",
          reason:           "Starting salary",
          effective_date:   profile.employment_start_date,
          changed_by:       @current_admin.id
        )

        if @start_probation && profile.employment_type != "contractor"
          probation = Probations::StartService.call(profile: profile, user: @current_admin)
          raise probation.error if probation.failure?
        end

        Result.success(profile)
      end
    rescue => e
      Result.failure(e.message)
    end
  end
end
