module Admin
  # How much leave each studio has taken.
  class TeamLeaveController < ApplicationController
    include LeaveYear
    before_action :require_hr!
    before_action :set_leave_year

    def show
      @groups = Leave::TeamUsage.new(company: @current_company, year: @year).all_groups
    end
  end
end
