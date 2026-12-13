module Admin
  # HR: every personal section of a self-assessment, section 3 included.
  # Company feedback is anonymous and is never shown here.
  class SelfAssessmentsController < ApplicationController
    before_action :require_hr!
    before_action :set_self_assessment

    def show
      authorize @self_assessment, :admin_show?
    end

    def reopen
      authorize @self_assessment, :reopen?
      result = SelfAssessments::ReopenService.call(self_assessment: @self_assessment, user: current_user, note: params[:note])
      if result.success?
        redirect_to admin_self_assessment_path(@current_company.slug, @self_assessment),
                    notice: "Sent back to #{@self_assessment.full_name || 'the employee'} as a draft."
      else
        redirect_to admin_self_assessment_path(@current_company.slug, @self_assessment), alert: result.error
      end
    end

    private

    def set_self_assessment
      @self_assessment = SelfAssessmentPolicy.visible_to(@current_membership)
                           .where(company_id: @current_company.id)
                           .includes(:scores, :review_cycle, :reopener, :shout_out_employee,
                                     employee_profile: [:team, { company_membership: :user }])
                           .find(params[:id])
    end
  end
end
