require "csv"

module Admin
  # HR: the applications list (with CSV export), the candidate page and the
  # actions on it. Managers use Manager::JobApplicationsController.
  class JobApplicationsController < ApplicationController
    include RecruitmentAccess

    STAGE_GROUPS = { "active" => JobApplication::ACTIVE_STAGES, "closed" => JobApplication::CLOSED_STAGES }.freeze

    before_action :require_hr!
    before_action :set_application, except: [:index]

    def index
      authorize JobApplication.new(company: @current_company)
      @openings = @current_company.job_openings.where.not(status: "draft").order(:title)
      @teams    = @current_company.teams.order(:name)
      scope = filtered_scope

      respond_to do |format|
        format.html do
          @pagy, @applications = pagy(scope.includes(:candidate, :job_opening, :team).order(created_at: :desc), items: 50)
        end
        format.csv do
          send_data to_csv(scope.includes(:candidate, :job_opening, :team).order(created_at: :desc)),
                    filename: "applications-#{Date.current}.csv", type: "text/csv"
        end
      end
    end

    def show
      authorize @application
      load_candidate_page
    end

    def update
      authorize @application
      if @application.update(params.require(:job_application).permit(:source, :source_detail))
        redirect_to admin_job_application_path(@current_company.slug, @application), notice: "Application updated."
      else
        redirect_to admin_job_application_path(@current_company.slug, @application),
                    alert: @application.errors.full_messages.to_sentence
      end
    end

    def move_stage
      authorize @application
      to = params[:stage].to_s

      # From the board: Unsuccessful needs a reason, so go to the candidate page.
      if to == "unsuccessful" && params[:reason].blank?
        return redirect_to admin_job_application_path(@current_company.slug, @application, stage: "unsuccessful"),
                           alert: "Choose a reason before marking the application unsuccessful."
      end

      result = Recruitment::MoveStageService.call(
        application: @application, user: current_user, to_stage: to,
        reason: params[:reason], note: params[:note], send_email: params[:send_email]
      )
      notice = result.success? ? "Moved #{@application.candidate.full_name} to #{@application.stage_label}." : nil
      if params[:return_to] == "board"
        redirect_to board_path(@application), notice: notice, alert: result.error
      else
        redirect_to admin_job_application_path(@current_company.slug, @application), notice: notice, alert: result.error
      end
    end

    def rate
      authorize @application
      rating = params[:rating].to_i
      if (1..5).cover?(rating) && @application.update(rating: rating)
        redirect_to admin_job_application_path(@current_company.slug, @application), notice: "Rating saved."
      else
        redirect_to admin_job_application_path(@current_company.slug, @application), alert: "Choose a rating from 1 to 5."
      end
    end

    def cv
      stream_cv(@application)
    end

    def cover_letter_file
      stream_cover_letter_file(@application)
    end

    def convert_to_employee
      if @application.employee_profile
        return redirect_to admin_employee_profile_path(@current_company.slug, @application.employee_profile)
      end
      authorize @application
      result = Recruitment::ConvertToEmployeeService.prefill(application: @application)
      if result.success?
        redirect_to new_admin_company_membership_path(@current_company.slug, job_application_id: @application.id)
      else
        redirect_to admin_job_application_path(@current_company.slug, @application), alert: result.error
      end
    end

    private

    def set_application
      @application = find_visible_application(params[:id])
    end

    def board_path(application)
      if application.job_opening
        admin_job_opening_path(@current_company.slug, application.job_opening)
      else
        admin_general_job_applications_path(@current_company.slug)
      end
    end

    def load_candidate_page
      @candidate     = @application.candidate
      @interviews    = @application.interviews.includes(interviewer: :company_memberships).to_a
      @notes         = @application.notes.includes(:author).to_a
      @history       = @application.stage_changes.includes(:changer).to_a
      @others        = @application.other_applications.to_a
      @interviewers  = Recruitment::ScheduleInterviewService.eligible_interviewers(@application)
      @preset_stage  = JobApplication::STAGES.key?(params[:stage]) ? params[:stage] : @application.stage
    end

    def filtered_scope
      scope = visible_applications
      @stage = params[:stage].presence
      if STAGE_GROUPS.key?(@stage)
        scope = scope.where(stage: STAGE_GROUPS[@stage])
      elsif JobApplication::STAGES.key?(@stage)
        scope = scope.where(stage: @stage)
      else
        @stage = nil
      end

      @job_opening_id = params[:job_opening_id].presence
      if @job_opening_id == "general"
        scope = scope.where(job_opening_id: nil)
      elsif @job_opening_id
        scope = scope.where(job_opening_id: @job_opening_id)
      end

      @source = JobApplication::SOURCES.key?(params[:source]) ? params[:source] : nil
      scope = scope.where(source: @source) if @source

      @team_id = params[:team_id].presence
      scope = scope.where(team_id: @team_id) if @team_id

      @from = parse_date(params[:from])
      @to   = parse_date(params[:to])
      scope = scope.where("job_applications.created_at >= ?", @from.beginning_of_day) if @from
      scope = scope.where("job_applications.created_at <= ?", @to.end_of_day) if @to

      @query = params[:q].to_s.strip
      if @query.present?
        q = "%#{ActiveRecord::Base.sanitize_sql_like(@query.downcase)}%"
        scope = scope.joins(:candidate).where(
          "lower(candidates.first_name || ' ' || candidates.last_name) LIKE :q OR lower(candidates.email) LIKE :q", q: q
        )
      end
      scope
    end

    def parse_date(value)
      Date.iso8601(value.to_s)
    rescue ArgumentError
      nil
    end

    # No CV files, only the record. Cells starting with = + - @ are prefixed
    # so spreadsheet apps don't run them as formulas.
    def to_csv(scope)
      CSV.generate do |csv|
        csv << ["Name", "Email", "Phone", "Opening", "Studio", "Stage", "Source", "Source detail", "Rating",
                "Applied", "Stage changed", "Rejection reason"]
        scope.each do |a|
          csv << [a.candidate.full_name, a.candidate.email, a.candidate.phone, a.opening_title, a.studio_name, a.stage_label,
                  a.source_label, a.source_detail, a.rating, a.created_at.to_date, a.stage_changed_at.to_date,
                  a.rejection_reason_label].map { |v| csv_safe(v) }
        end
      end
    end

    def csv_safe(value)
      s = value.to_s
      s.match?(/\A[=+\-@\t\r]/) ? "'#{s}" : s
    end
  end
end
