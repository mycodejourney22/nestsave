module OrgChart
  # Everything a colleague may see about someone, and nothing else. Pages open
  # to employees are built from this, never from a membership or profile, so a
  # private field can't reach them by accident. Don't add contact details here.
  #
  # manager and reports are other Persons.
  class Person
    attr_reader :id, :name, :job_title, :department, :team, :manages, :manager, :reports

    def initialize(id:, name:, job_title:, department:, team:, manages:)
      @id         = id
      @name       = name
      @job_title  = job_title
      @department = department
      @team       = team    # name of the team they work in
      @manages    = manages # name of the team they manage
      @reports    = []
    end

    def initials
      name.split.first(2).map { |w| w[0].upcase }.join
    end

    def first_name = name.split.first

    # Everyone below this person, top down, as [person, levels below].
    def descendants(depth = 1)
      reports.flat_map { |p| [[p, depth], *p.descendants(depth + 1)] }
    end

    # Their manager, their manager's manager, and so on to the top.
    def managers_above
      manager ? [manager, *manager.managers_above] : []
    end

    # Used by the Builder only.
    def report_to(manager)
      @manager = manager
      manager.reports << self
    end

    def inspect = "#<OrgChart::Person #{name}>"
  end
end
