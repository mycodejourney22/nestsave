module Recruitment
  # The studio (team) an application is for. A role with one studio needs no
  # choice; otherwise the chosen team_id must be one the role is offered at.
  # Returns nil when no valid studio was chosen (or there is no opening).
  module StudioChoice
    def self.resolve(opening, team_id)
      return nil unless opening
      teams = opening.available_teams.to_a
      return teams.first if teams.size == 1
      teams.find { |t| t.id == team_id.to_s }
    end

    # A role whose studios have all been deactivated still takes applications.
    def self.required?(opening)
      opening.present? && opening.available_teams.exists?
    end
  end
end
