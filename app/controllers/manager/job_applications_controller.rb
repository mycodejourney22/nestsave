module Manager
  # Team managers: read-only view of their own team's candidates
  # (shortlisted onwards), plus notes and feedback on their own interviews.
  class JobApplicationsController < ApplicationController
    include RecruitmentAccess

    before_action :require_team_manager!
    before_action :set_application, except: [:index]

    def index
      authorize JobApplication.new(company: @current_company)
      @applications = visible_applications.includes(:candidate, :team, :job_opening)
                                          .order(stage_changed_at: :asc).to_a
      @interviews = Interview.where(job_application_id: visible_applications.select(:id))
                             .where(interviewer_id: current_user.id)
                             .includes(job_application: [:candidate, :job_opening])
                             .order(scheduled_at: :asc).to_a
    end

    def show
      authorize @application
      @candidate = @application.candidate
      @interviews = @application.interviews.includes(:interviewer).to_a
      @notes      = @application.notes.includes(:author).to_a
      @history    = @application.stage_changes.includes(:changer).to_a
    end

    def cv
      stream_cv(@application)
    end

    def cover_letter_file
      stream_cover_letter_file(@application)
    end

    private

    def set_application
      @application = find_visible_application(params[:id])
    end
  end
end
