module OrgChart
  # The finished organogram, made of Persons. Built by OrgChart::Builder.
  class Chart
    # rows: [person, levels below the manager or the top of the column]
    Column = Struct.new(:manager, :team, :rows, keyword_init: true) do
      def size = rows.size
      def include?(person) = manager.equal?(person) || rows.any? { |p, _| p.equal?(person) }
    end

    attr_reader :owner, :team_columns, :no_team_manager

    def initialize(people:, owner:, team_columns:, no_team_manager:)
      @people          = people # by membership id
      @owner           = owner
      @team_columns    = team_columns
      @no_team_manager = no_team_manager # a Column, or nil when empty
    end

    def person(id) = @people[id]
    def size       = @people.size
    def columns    = [*team_columns, no_team_manager].compact
  end
end
