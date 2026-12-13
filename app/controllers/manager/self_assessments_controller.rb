module Manager
  # Team managers: their own team's SUBMITTED self-assessments, sections 1, 2
  # and 5 only. Section 3 (about the manager) is HR only.
  class SelfAssessmentsController < ApplicationController
    before_action :require_team_manager_role!

    def index
      @self_assessments = visible
                            .joins(:review_cycle).where(review_cycles: { deleted_at: nil })
                            .includes(:review_cycle, employee_profile: { company_membership: :user })
                            .order("review_cycles.period_end DESC, self_assessments.submitted_at DESC")
    end

    def show
      @self_assessment = visible.includes(:scores, :review_cycle, employee_profile: [:team, { company_membership: :user }])
                                .find_by(id: params[:id])
      # Not on their team (or not submitted yet): same as any other denial.
      raise Pundit::NotAuthorizedError unless @self_assessment
      authorize @self_assessment, :manager_show?
    end

    private

    def visible
      SelfAssessmentPolicy.visible_to(@current_membership).where(company_id: @current_company.id)
    end

    def require_team_manager_role!
      return if @current_membership&.team_manager?
      redirect_to root_path, alert: "Access denied."
    end
  end
end
