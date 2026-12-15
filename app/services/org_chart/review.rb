module OrgChart
  # Everything on HR's "Reporting lines" page. HR only: never use it on a page
  # open to employees.
  class Review
    Entry = Struct.new(:row, :line, :manager, :team, :managed_team, keyword_init: true) do
      delegate :id, :name, :job_title, :role, :profile_id, :reports_to_id, to: :row
      def editable? = %i[hr owner none].include?(line.source)
    end
    TeamCheck = Struct.new(:team, :names, keyword_init: true)

    attr_reader :directory
    delegate :owner, to: :directory

    def initialize(company)
      @directory = Directory.new(company)
      @resolver  = ManagerResolver.new(@directory)
    end

    # The owner, then people whose line can be changed, then people in managed teams.
    def entries
      @entries ||= @directory.rows.map { |row| entry(row) }
                             .sort_by.with_index { |e, i| [order(e), i] }
    end

    # Active teams with staff and no team manager.
    def teams_without_manager
      @teams_without_manager ||= begin
        staff = @directory.rows.group_by(&:team_id)
        @directory.teams.values.filter_map do |team|
          next if staff[team.id].blank? || @directory.team_manager(team.id)
          TeamCheck.new(team: team, names: staff[team.id].map(&:name))
        end
      end
    end

    def ignored_lines = entries.select { |e| e.line.ignored }
    def count         = teams_without_manager.size + ignored_lines.size

    def without_job_title = entries.select { |e| e.job_title.blank? }
    def super_admins      = @directory.rows.select { |r| r.role == "super_admin" }

    # Who this person can be set to report to. The owner is the default option.
    def choices_for(entry)
      @directory.rows.reject { |r| r.id == entry.id || r.id == owner&.id }.map { |r| [r.name, r.id] }
    end

    private

    def entry(row)
      line = @resolver.line(row.id)
      Entry.new(row: row, line: line, manager: @directory.row(line.manager_id),
                team: @directory.teams[row.team_id],
                managed_team: (@directory.teams[row.managed_team_id] if row.role == "team_manager"))
    end

    def order(entry)
      case entry.line.source
      when :top  then 0
      when :team then 3
      else entry.managed_team ? 1 : 2
      end
    end
  end
end
