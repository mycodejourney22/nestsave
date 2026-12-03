module Manager
  # Feedback only, on interviews where the manager is the interviewer.
  class InterviewsController < ApplicationController
    include RecruitmentAccess

    before_action :require_team_manager!

    def update
      application = find_visible_application(params[:job_application_id])
      interview = application.interviews.find(params[:id])
      authorize interview

      attrs = params.require(:interview).permit(:feedback, :score, :recommendation)
      attrs[:score] = nil if attrs[:score].blank?
      attrs[:recommendation] = nil if attrs[:recommendation].blank?

      if interview.update(attrs)
        redirect_to manager_job_application_path(@current_company.slug, application, anchor: "interviews"),
                    notice: "Feedback saved."
      else
        redirect_to manager_job_application_path(@current_company.slug, application, anchor: "interviews"),
                    alert: interview.errors.full_messages.to_sentence
      end
    end
  end
end
