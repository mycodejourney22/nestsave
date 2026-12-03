module Admin
  class InterviewsController < ApplicationController
    include RecruitmentAccess

    before_action :require_hr!
    before_action :set_application
    before_action :set_interview, only: [:update, :destroy]

    def create
      authorize Interview.new(job_application: @application), :create?
      result = Recruitment::ScheduleInterviewService.call(
        application: @application, user: current_user,
        params: params.require(:interview).permit(:scheduled_at, :mode, :location_or_link, :interviewer_id)
      )
      if result.success?
        back notice: "Interview scheduled."
      else
        back alert: result.error
      end
    end

    def update
      authorize @interview
      if @interview.update(interview_params)
        back notice: "Interview updated."
      else
        back alert: @interview.errors.full_messages.to_sentence
      end
    end

    def destroy
      authorize @interview
      @interview.destroy!
      back notice: "Interview removed."
    end

    private

    def set_application
      @application = find_visible_application(params[:job_application_id])
    end

    def set_interview
      @interview = @application.interviews.find(params[:id])
    end

    def interview_params
      permitted = params.require(:interview).permit(:feedback, :score, :recommendation, :scheduled_at, :mode, :location_or_link)
      permitted[:score] = nil if permitted.key?(:score) && permitted[:score].blank?
      permitted[:recommendation] = nil if permitted.key?(:recommendation) && permitted[:recommendation].blank?
      permitted
    end

    def back(flash_opts)
      redirect_to admin_job_application_path(@current_company.slug, @application, anchor: "interviews"), flash_opts
    end
  end
end
