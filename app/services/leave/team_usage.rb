module Leave
  # How much annual leave a group of people has taken in a year.
  #
  # Counted from the dates of approved requests, not LeaveBalance#used_days,
  # which goes up on approval even when the leave is months away.
  class TeamUsage
    Person = Struct.new(:profile, :allowance, :taken, :booked, :pending, keyword_init: true) do
      def name    = profile.full_name || profile.company_membership.display_name
      def left    = allowance - taken - booked
      def percent = TeamUsage.percent(taken, allowance)
      def booked_percent = TeamUsage.percent(taken + booked, allowance) - percent
      def nothing_planned? = (taken + booked + pending).zero? && allowance.positive?
    end

    Group = Struct.new(:team, :people, keyword_init: true) do
      def name      = team&.name || "No studio"
      def allowance = people.sum(&:allowance)
      def taken     = people.sum(&:taken)
      def booked    = people.sum(&:booked)
      def left      = people.sum(&:left)
      def percent   = TeamUsage.percent(taken, allowance)
      def booked_percent = TeamUsage.percent(taken + booked, allowance) - percent
    end

    def self.percent(part, whole)
      whole.positive? ? (part * 100.0 / whole).round.clamp(0, 100) : 0
    end

    def initialize(company:, year: Date.current.year)
      @company = company
      @year    = year
      @from    = Date.new(year, 1, 1)
      @to      = Date.new(year, 12, 31)
    end

    def for_team(team)
      groups(profiles.where(team_id: team.id)).first || Group.new(team: team, people: [])
    end

    # Least leave taken first, people without a studio last.
    def all_groups
      groups(profiles).sort_by { |g| [g.team ? 0 : 1, g.percent, g.name.downcase] }
    end

    private

    def profiles
      EmployeeProfile.where(deleted_at: nil)
                     .where(employment_start_date: ..@to)
                     .joins(:company_membership)
                     .merge(CompanyMembership.active.where(company_id: @company.id))
                     .includes(:team, company_membership: :user)
    end

    def groups(scope)
      list     = scope.to_a
      balances = LeaveBalance.where(employee_profile: list, leave_type: leave_types, year: @year)
                             .index_by { |b| [b.employee_profile_id, b.leave_type_id] }
      requests = LeaveRequest.where(employee_profile: list, leave_type: leave_types,
                                    status: %w[pending manager_approved approved])
                             .where("start_date <= ? AND end_date >= ?", @to, @from)
                             .group_by(&:employee_profile_id)

      list.group_by(&:team).map do |team, members|
        people = members.map { |profile| person(profile, balances, requests.fetch(profile.id, [])) }
        # Least planned first: these are the people to talk to.
        Group.new(team: team, people: people.sort_by { |p| [p.percent + p.booked_percent, p.percent, p.name.downcase] })
      end
    end

    def person(profile, balances, requests)
      approved, pending = requests.partition(&:approved?)
      in_year = approved.sum { |r| r.days_between(@from, @to) }
      taken   = approved.sum { |r| r.days_between(@from, [@to, Date.current].min) }
      Person.new(
        profile:   profile,
        allowance: leave_types.sum { |type| allowance(profile, type, balances) },
        taken:     taken,
        booked:    in_year - taken,
        pending:   pending.sum { |r| r.days_between(@from, @to) }
      )
    end

    def allowance(profile, type, balances)
      balance = balances[[profile.id, type.id]] ||
                LeaveBalance.build_default(profile: profile, leave_type: type, year: @year)
      balance.employee_profile = profile
      balance.leave_type       = type
      balance.full_year_allowance
    end

    def leave_types
      @leave_types ||= @company.leave_types.active.annual.with_balance.to_a
    end
  end
end
