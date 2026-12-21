module CheckIns
  # Creates a month's `due` check-ins: one for every active person with a
  # manager. Safe to run any number of times.
  class OpenMonthService
    # Joining on or after this day means the first check-in is next month.
    CUTOFF_DAY = 15

    def self.call(month:, company: nil)
      companies = company ? [company] : Company.active.where(check_ins_enabled: true)
      Result.success(companies.sum { |c| new(c, month.beginning_of_month).call })
    end

    def initialize(company, month)
      @company = company
      @month   = month
    end

    def call
      return 0 unless @company.check_ins_enabled?
      return 0 if @company.check_ins_start_on && @month < @company.check_ins_start_on

      lines  = ReportingLines.new(@company)
      joined = joined_dates
      rows   = lines.active_ids.filter_map do |id|
        manager_id = lines.manager_id(id)
        next if manager_id.nil? || joined.fetch(id) >= @month + (CUTOFF_DAY - 1)
        { company_id: @company.id, manager_membership_id: manager_id, report_membership_id: id, month: @month }
      end
      return 0 if rows.empty?
      # The unique index skips anyone who already has one.
      CheckIn.transaction { CheckIn.insert_all(rows, returning: :id).rows.size }
    end

    private

    # Employment start date, or when they were added if HR hasn't set one.
    def joined_dates
      starts = EmployeeProfile.where(deleted_at: nil).joins(:company_membership)
                              .where(company_memberships: { company_id: @company.id })
                              .pluck(:company_membership_id, :employment_start_date).to_h
      CompanyMembership.where(company_id: @company.id).pluck(:id, :created_at)
                       .to_h { |id, created| [id, starts[id] || created.to_date] }
    end
  end
end
