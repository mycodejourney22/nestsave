module OrgChart
  # Sets or clears one person's reports_to. Display only: never changes a role,
  # a team, or who approves anything.
  class SetReportingLineService
    def self.call(membership:, reports_to_id:)
      new(membership, reports_to_id).call
    end

    def initialize(membership, reports_to_id)
      @membership    = membership
      @company       = membership.company
      @reports_to_id = reports_to_id.presence
    end

    def call
      # Locked so two changes saved together can't make a loop between them.
      @company.with_lock do
        directory = Directory.new(@company)
        row       = directory.row(@membership.id)
        next Result.failure("#{@membership.display_name} is not active.") unless row
        next Result.failure("#{row.name} is the owner, so they report to nobody.") if directory.owner&.id == row.id

        if (manager = ManagerResolver.new(directory).team_manager_for(row))
          team = directory.teams[row.team_id].name
          next Result.failure("#{row.name} reports to #{manager.name} through the #{team} team. Change the team to change this.")
        end

        # Choosing the owner is the same as the default.
        target = @reports_to_id == directory.owner&.id ? nil : @reports_to_id
        if target && directory.row(target).nil?
          next Result.failure("Choose someone who is active in this company.")
        end

        if @membership.update(reports_to_id: target)
          Result.success(@membership)
        else
          Result.failure(@membership.errors.full_messages.to_sentence)
        end
      end
    end
  end
end
