module Probations
  # One-off, run by hand after deploy (bin/rails probations:backfill).
  # Starts a probation for active employees who started in the last 3 months
  # and have never had one. Reviews already past their date come in as due,
  # so they show as overdue.
  class BackfillService
    def self.call(company: nil, today: Date.current, io: nil)
      new(company, today, io).call
    end

    def initialize(company, today, io)
      @company = company
      @today   = today
      @io      = io
    end

    def call
      created = []
      eligible_profiles.find_each do |profile|
        result = StartService.call(profile: profile, user: nil, today: @today)
        if result.success?
          created << result.value
          say "Started probation for #{profile.company_membership.display_name} " \
              "(#{profile.company_membership.company.name}): #{result.value.starts_on} → #{result.value.ends_on}"
        else
          say "Skipped #{profile.company_membership.display_name}: #{result.error}"
        end
      end
      say "#{created.size} #{'probation'.pluralize(created.size)} created."
      Result.success(created)
    end

    private

    def eligible_profiles
      scope = EmployeeProfile.kept
        .joins(company_membership: :company)
        .where(company_memberships: { status: "active", deleted_at: nil })
        .merge(Company.active)
        .where(employment_start_date: (@today - Probation::DEFAULT_LENGTH_MONTHS.months)..@today)
        .where.not(employment_type: "contractor")
        .where.not(id: Probation.kept.select(:employee_profile_id))
        .includes(company_membership: [:user, :company])
      scope = scope.where(company_memberships: { company_id: @company.id }) if @company
      scope
    end

    def say(line)
      @io&.puts(line)
    end
  end
end
