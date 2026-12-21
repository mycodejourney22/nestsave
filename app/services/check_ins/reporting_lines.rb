module CheckIns
  # Who manages whom right now, from OrgChart::ManagerResolver. Built from
  # database rows only, so a "View as" preview gets the real position.
  class ReportingLines
    def initialize(company)
      @directory = OrgChart::Directory.new(company)
      @resolver  = OrgChart::ManagerResolver.new(@directory)
    end

    def active_ids = @directory.rows.map(&:id)
    def active?(id) = @directory.row(id).present?
    def owner?(id)  = id == @directory.owner&.id
    def manager_id(id) = @resolver.line(id)&.manager_id
    def report_ids(manager_id) = active_ids.select { |id| manager_id(id) == manager_id }

    # Active people nobody can check in with, because there's no owner.
    def without_manager_ids = active_ids.reject { |id| owner?(id) || manager_id(id) }
  end
end
