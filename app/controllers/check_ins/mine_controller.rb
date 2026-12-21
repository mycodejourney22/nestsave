module CheckIns
  # My check-ins as the direct report. Never the private note.
  class MineController < BaseController
    def index
      authorize @current_company, policy_class: CheckInPolicy
      lines  = ReportingLines.new(@current_company)
      @owner = lines.owner?(@current_membership.id)
      mine   = with_people(CheckInPolicy.visible_to(@current_membership)
                 .where(report_membership_id: @current_membership.id)).order(month: :desc).to_a
      @month   = Date.current.beginning_of_month
      @current = mine.find { |c| c.month == @month }
      @history = mine - [@current]
      # The owner reports to nobody, so their check-ins page is their team.
      return redirect_to(check_ins_team_index_path(@current_company.slug)) if @owner && mine.empty? && !check_in_preview?

      @manager       = @current_company.company_memberships.active.find_by(id: lines.manager_id(@current_membership.id))
      @last_asked_at = RequestService.last_asked_at(@current_membership)
    end
  end
end
