module OrgChart
  # Builds the organogram: who everyone reports to, and the columns it's drawn in.
  class Builder
    def self.call(company) = new(Directory.new(company)).call

    def initialize(directory)
      @directory = directory
      @resolver  = ManagerResolver.new(directory)
    end

    def call
      people = @directory.rows.to_h { |row| [row.id, person(row)] }
      @directory.rows.each do |row|
        manager = people[@resolver.line(row.id).manager_id]
        people[row.id].report_to(manager) if manager
      end

      owner = people[@directory.owner&.id]
      # With no owner, everyone without a manager is at the top.
      top = owner ? owner.reports : people.values.select { |p| p.manager.nil? }
      leads, others = top.partition { |p| lead_ids.include?(p.id) }

      Chart.new(people: people, owner: owner,
                team_columns:    leads.sort_by { |p| p.manages.downcase }.map { |p| team_column(p) },
                no_team_manager: others_column(others))
    end

    private

    # The team managers people report to. A second manager of the same team
    # isn't one, so they're listed under "No team manager".
    def lead_ids
      @lead_ids ||= @directory.teams.keys.filter_map { |id| @directory.team_manager(id)&.id }.to_set
    end

    def team_column(manager)
      Chart::Column.new(manager: manager, team: manager.manages, rows: manager.descendants(0))
    end

    def others_column(people)
      return if people.empty?
      Chart::Column.new(rows: people.flat_map { |p| [[p, 0], *p.descendants(1)] })
    end

    def person(row)
      Person.new(id: row.id, name: row.name, job_title: row.job_title, department: row.department,
                 team: @directory.teams[row.team_id]&.name,
                 manages: (@directory.teams[row.managed_team_id]&.name if row.role == "team_manager"))
    end
  end
end
