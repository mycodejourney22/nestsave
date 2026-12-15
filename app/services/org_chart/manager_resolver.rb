module OrgChart
  # The one place that decides who reports to whom. First match wins:
  #
  #   1. The owner reports to nobody.
  #   2. An `employee` in an active team reports to its active team manager.
  #   3. reports_to, an optional exception set by HR, if that person is active.
  #   4. Everyone else reports to the owner.
  #
  # Rule 2 comes before 3 so the organogram matches the team manager who
  # approves leave and writes reviews.
  class ManagerResolver
    # source:  :top, :team, :hr, :owner, or :none (there is no active super admin)
    # ignored: why a reports_to isn't used, :inactive or :loop
    Line = Struct.new(:manager_id, :source, :ignored, keyword_init: true)

    # Would this person be part of a loop if they reported to reports_to_id?
    def self.loop_if?(membership:, reports_to_id:)
      directory = Directory.new(membership.company)
      row = directory.row(membership.id) or return false
      row.reports_to_id = reports_to_id
      new(directory).line(row.id).ignored == :loop
    end

    def initialize(directory)
      @directory = directory
      @lines     = directory.rows.to_h { |row| [row.id, resolve(row)] }
      break_loops
    end

    def line(id) = @lines[id]

    # The team manager this person reports to by rule 2, or nil.
    def team_manager_for(row)
      return if row.role != "employee" || row.team_id.nil?
      @directory.team_manager(row.team_id, except_id: row.id)
    end

    private

    def resolve(row)
      return Line.new(source: :top) if row.id == owner_id

      if (manager = team_manager_for(row))
        Line.new(manager_id: manager.id, source: :team)
      elsif row.reports_to_id.nil? || row.reports_to_id == owner_id
        under_owner
      elsif row.reports_to_id == row.id
        under_owner(ignored: :loop)
      elsif @directory.row(row.reports_to_id)
        Line.new(manager_id: row.reports_to_id, source: :hr)
      else
        under_owner(ignored: :inactive)
      end
    end

    def under_owner(ignored: nil)
      Line.new(manager_id: owner_id, source: owner_id ? :owner : :none, ignored: ignored)
    end

    def owner_id = @directory.owner&.id

    # A team move can create a loop after reports_to was saved. Everyone in the
    # loop whose line was set by HR goes back under the owner. There is always
    # at least one: rule 2 goes from an employee to a team manager, never on.
    def break_loops
      checked = {}
      @lines.each_key do |start|
        path = []
        id   = start
        while id && !checked[id]
          checked[id] = true
          path << id
          id = @lines[id].manager_id
        end
        next unless id && (from = path.index(id))

        path[from..].each { |member| @lines[member] = under_owner(ignored: :loop) if @lines[member].source == :hr }
      end
    end
  end
end
