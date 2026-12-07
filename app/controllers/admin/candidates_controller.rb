module Admin
  # Candidate records (HR only). "Add a CV" is #new / #create.
  class CandidatesController < ApplicationController
    include RecruitmentAccess

    before_action :require_hr!
    before_action :set_candidate, only: [:show, :edit, :update, :destroy]

    # The candidates list is the applications list view.
    def index
      authorize Candidate.new(company: @current_company)
      redirect_to admin_job_applications_path(@current_company.slug, request.query_parameters)
    end

    def show
      authorize @candidate
      latest = @candidate.job_applications.order(created_at: :desc).first
      if latest
        redirect_to admin_job_application_path(@current_company.slug, latest)
      else
        redirect_to admin_job_applications_path(@current_company.slug), alert: "This candidate has no applications."
      end
    end

    # Screen 4: Add a CV.
    def new
      authorize Candidate.new(company: @current_company)
      @form = { "job_opening_id" => params[:job_opening_id], "stage" => "new", "source" => "referral" }
      load_form_options
    end

    def create
      authorize Candidate.new(company: @current_company)
      form = params.fetch(:candidate, {})
      result = Recruitment::AddCandidateService.call(
        company: @current_company, user: current_user,
        params: candidate_params, cv: uploaded_file(form[:cv])
      )

      if result.success?
        redirect_to admin_job_application_path(@current_company.slug, result.value), notice: "Candidate added."
      else
        @errors = Array(result.error)
        @form   = candidate_params.to_h
        @existing = Candidate.find_by_email(@current_company, @form["email"])
        load_form_options
        render :new, status: :unprocessable_entity
      end
    end

    def edit
      authorize @candidate
    end

    def update
      authorize @candidate
      if @candidate.update(params.require(:candidate).permit(:first_name, :last_name, :email, :phone, :location, :linkedin_url))
        redirect_to admin_candidate_path(@current_company.slug, @candidate), notice: "Candidate updated."
      else
        render :edit, status: :unprocessable_entity
      end
    end

    # Data-removal request: soft delete and purge every CV.
    def destroy
      authorize @candidate
      name = @candidate.full_name
      @candidate.erase!
      redirect_to admin_job_openings_path(@current_company.slug),
                  notice: "#{name} and their CV have been deleted."
    end

    # JSON for the duplicate notice on "Add a CV". Only this company's candidates.
    def check_email
      authorize Candidate.new(company: @current_company)
      candidate = Candidate.find_by_email(@current_company, params[:email])
      return render json: { exists: false } unless candidate

      last = candidate.job_applications.includes(:job_opening).order(created_at: :desc).first
      render json: {
        exists:  true,
        name:    candidate.full_name,
        message: duplicate_message(candidate, last)
      }
    end

    private

    def set_candidate
      @candidate = @current_company.candidates.find(params[:id])
    end

    def candidate_params
      params.fetch(:candidate, {}).permit(:first_name, :last_name, :email, :phone, :job_opening_id, :team_id,
                                          :stage, :source, :source_detail, :note, :consent)
    end

    def load_form_options
      @openings = @current_company.job_openings.open.order(:title)
      if @form["job_opening_id"].present? && @openings.none? { |o| o.id == @form["job_opening_id"] }
        extra = @current_company.job_openings.where.not(status: "draft").find_by(id: @form["job_opening_id"])
        @openings = @openings.to_a + [extra] if extra
      end
      @existing ||= nil
    end

    def duplicate_message(candidate, last)
      if last
        "#{candidate.full_name} applied for #{last.opening_title} in #{last.created_at.strftime('%B %Y')}. " \
          "This CV will be added to their existing record."
      else
        "This CV will be added to #{candidate.full_name}'s existing record."
      end
    end
    helper_method :duplicate_message
  end
end
