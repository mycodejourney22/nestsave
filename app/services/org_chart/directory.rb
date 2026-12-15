module OrgChart
  # A company's active people and teams, in two queries however many there are.
  # Reads named columns only: no email, phone or anything else private.
  # Rows are internal. Pages open to employees get OrgChart::Person instead.
  class Directory
    Row = Struct.new(:id, :role, :managed_team_id, :reports_to_id, :created_at, :name,
                     :profile_id, :job_title, :team_id, :department, keyword_init: true)
    TeamRow = Struct.new(:id, :name, :updated_at, keyword_init: true)

    attr_reader :company, :rows, :teams, :owner

    def initialize(company)
      @company = company
      @rows    = load_rows
      @teams   = company.teams.active.order(:name).pluck(:id, :name, :updated_at)
                        .to_h { |id, name, at| [id, TeamRow.new(id: id, name: name, updated_at: at)] }
      @owner   = Owner.pick(@rows, company.owner_membership_id)
    end

    def row(id) = rows_by_id[id]

    def rows_by_id
      @rows_by_id ||= @rows.index_by(&:id)
    end

    # The team manager people in this team report to: the oldest, as in
    # Probations::Notifier. Nil when the team is inactive or has none.
    def team_manager(team_id, except_id: nil)
      return unless teams.key?(team_id)
      (managers_by_team[team_id] || []).find { |r| r.id != except_id }
    end

    private

    def managers_by_team
      @managers_by_team ||= @rows.select { |r| r.role == "team_manager" && r.managed_team_id }
                                 .sort_by { |r| [r.created_at, r.id] }.group_by(&:managed_team_id)
    end

    def load_rows
      CompanyMembership.active.where(company_id: @company.id)
        .joins("LEFT JOIN users ON users.id = company_memberships.user_id")
        .joins("LEFT JOIN employee_profiles ON employee_profiles.company_membership_id = company_memberships.id AND employee_profiles.deleted_at IS NULL")
        .joins("LEFT JOIN departments ON departments.id = employee_profiles.department_id AND departments.deleted_at IS NULL")
        .pluck("company_memberships.id", "company_memberships.role", "company_memberships.team_id",
               "company_memberships.reports_to_id", "company_memberships.created_at",
               "users.full_name", "company_memberships.invited_name",
               "employee_profiles.id", "employee_profiles.preferred_name", "employee_profiles.job_title",
               "employee_profiles.team_id", "departments.name")
        .map do |id, role, managed, reports_to, created, full_name, invited, profile_id, preferred, title, team_id, department|
          Row.new(id: id, role: role, managed_team_id: managed, reports_to_id: reports_to, created_at: created,
                  name: preferred.presence || full_name.presence || invited.presence || "—",
                  profile_id: profile_id, job_title: title.presence, team_id: team_id, department: department)
        end
        .sort_by { |r| [r.name.downcase, r.id] }
    end
  end
end
