module CheckIns
  # My direct reports this month, as the manager.
  class TeamController < BaseController
    def index
      authorize @current_company, :team?, policy_class: CheckInPolicy
      @month  = Date.current.beginning_of_month
      managed = CheckInPolicy.managed_by(@current_membership)
      this_month = with_people(managed.where(month: @month)).to_a
      @by_report = this_month.index_by(&:report_membership_id)

      ids = ReportingLines.new(@current_company).report_ids(@current_membership.id) | @by_report.keys
      @people = @current_company.company_memberships.where(id: ids).includes(:user, :employee_profile)
                                .sort_by { |m| m.display_name.downcase }

      # The last one this manager held with each person, for its agreed actions.
      @previous = managed.where(report_membership_id: ids, status: %w[logged confirmed]).where(month: ...@month)
                         .order(:month).index_by(&:report_membership_id)
      # Last month's missed ones can still be logged for a few days.
      @late = with_people(managed.missed.where(month: @month.prev_month)).select { |c| policy(c).log? }

      counted = this_month.reject(&:cancelled?)
      @total  = counted.size
      @done   = counted.count(&:done?)
    end
  end
end
