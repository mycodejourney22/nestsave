module Manager
  # How much leave the studio manager's own team has taken.
  class TeamLeaveController < ApplicationController
    include LeaveYear
    before_action :require_team_manager!
    before_action :set_leave_year

    def show
      return redirect_to admin_team_leave_path(@current_company.slug) if @current_membership.hr_or_above?

      team   = @current_membership.team
      @group = Leave::TeamUsage.new(company: @current_company, year: @year).for_team(team) if team
    end
  end
end
