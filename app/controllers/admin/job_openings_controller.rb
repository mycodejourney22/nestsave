module Admin
  # Job openings (HR only): the openings list, the hiring board, the opening
  # form and the lifecycle actions. Rules live in Recruitment::*OpeningService.
  class JobOpeningsController < ApplicationController
    include RecruitmentAccess

    STATUSES = %w[open draft closed].freeze

    before_action :require_hr!
    before_action :set_opening, except: [:index, :new, :create, :general]

    def index
      authorize new_opening, :index?
      @status  = STATUSES.include?(params[:status]) ? params[:status] : "open"
      @team_id = params[:team_id].presence
      @teams   = @current_company.teams.active.order(:name)

      base = @current_company.job_openings
      base = base.for_team(@team_id) if @team_id
      @status_counts = base.group(:status).count
      @openings = base.where(status: @status).includes(:hiring_manager, job_opening_teams: :team).ordered_for_status(@status).to_a
      @stage_counts = JobApplication.kept.where(job_opening_id: @openings.map(&:id))
                                    .group(:job_opening_id, :stage).count
      @show_settings = params[:settings].present? || !@current_company.careers_page_enabled?
    end

    # The hiring board.
    def show
      authorize @opening
      load_board(@opening)
    end

    # The board for general applications (no opening).
    def general
      authorize new_opening, :general?
      load_board(nil)
      render :show
    end

    def new
      @opening = new_opening
      @opening.assign_attributes(positions_count: 1, work_arrangement: "on_site", salary_period: "year",
                                 cover_letter_mode: "optional", employment_type: "full_time",
                                 closes_on: 4.weeks.from_now.to_date)
      authorize @opening
      load_form_options
    end

    def create
      @opening = JobOpening.new(opening_params.merge(company: @current_company))
      @opening.status     = :draft
      @opening.created_by = current_user.id
      @opening.updated_by = current_user.id
      authorize @opening

      if @opening.save
        publish_or_redirect(created: true)
      else
        load_form_options
        render :new, status: :unprocessable_entity
      end
    end

    def edit
      authorize @opening
      load_form_options
    end

    def update
      authorize @opening
      @opening.assign_attributes(opening_params)
      @opening.updated_by = current_user.id

      # A live (or closed, reopenable) role must stay complete enough to publish.
      saved = @opening.draft? ? @opening.save : @opening.save(context: :publish)
      if saved
        publish_or_redirect(created: false)
      else
        load_form_options
        render :edit, status: :unprocessable_entity
      end
    end

    def destroy
      authorize @opening
      result = Recruitment::DeleteOpeningService.call(opening: @opening, user: current_user)
      if result.success?
        redirect_to admin_job_openings_path(@current_company.slug, status: "draft"), notice: "Draft deleted."
      else
        redirect_back fallback_location: admin_job_openings_path(@current_company.slug), alert: result.error
      end
    end

    def publish
      authorize @opening
      result = Recruitment::PublishOpeningService.call(opening: @opening, user: current_user)
      if result.success?
        redirect_back fallback_location: admin_job_opening_path(@current_company.slug, @opening),
                      notice: "#{@opening.title} is now on your careers page."
      else
        redirect_to edit_admin_job_opening_path(@current_company.slug, @opening),
                    alert: "Before publishing, fill in: #{Array(result.error).to_sentence}"
      end
    end

    def close
      authorize @opening
      lifecycle(Recruitment::CloseOpeningService, "#{@opening.title} is closed and off the careers page.")
    end

    def reopen
      authorize @opening
      lifecycle(Recruitment::ReopenOpeningService, "#{@opening.title} is open again.")
    end

    def duplicate
      authorize @opening
      result = Recruitment::DuplicateOpeningService.call(opening: @opening, user: current_user)
      if result.success?
        redirect_to edit_admin_job_opening_path(@current_company.slug, result.value),
                    notice: "Copied as a new draft. Check the details before publishing."
      else
        redirect_back fallback_location: admin_job_openings_path(@current_company.slug), alert: result.error
      end
    end

    # The public application page, inside the admin layout. Works for drafts.
    def preview
      authorize @opening
    end

    private

    # Not built through the association, so nothing unsaved hangs off @current_company.
    def new_opening
      JobOpening.new(company: @current_company)
    end

    def set_opening
      @opening = @current_company.job_openings.includes(:department, :hiring_manager).find(params[:id])
    end

    def lifecycle(service, notice)
      result = service.call(opening: @opening, user: current_user)
      if result.success?
        redirect_back fallback_location: admin_job_openings_path(@current_company.slug), notice: notice
      else
        redirect_back fallback_location: admin_job_openings_path(@current_company.slug), alert: result.error
      end
    end

    def publish_or_redirect(created:)
      if params[:commit] == "publish" && @opening.draft?
        result = Recruitment::PublishOpeningService.call(opening: @opening, user: current_user)
        unless result.success?
          @publish_errors = Array(result.error)
          load_form_options
          return render :edit, status: :unprocessable_entity
        end
        return redirect_to admin_job_opening_path(@current_company.slug, @opening),
                           notice: "Published. #{@opening.title} is now on your careers page."
      end

      notice = if @opening.draft? then created ? "Draft saved." : "Draft updated."
               else "Changes saved."
               end
      redirect_to(@opening.draft? ? edit_admin_job_opening_path(@current_company.slug, @opening)
                                  : admin_job_opening_path(@current_company.slug, @opening),
                  notice: notice)
    end

    def opening_params
      permitted = %i[
        title department_id hiring_manager_id employment_type positions_count all_teams
        location work_arrangement salary_min salary_max salary_period salary_visible
        summary description responsibilities requirements nice_to_have benefits
        closes_on cover_letter_mode
      ]
      permitted << :hiring_need_id
      permitted << { studio_ids: [] }
      permitted << :slug unless @opening&.slug_locked?

      attrs = params.require(:job_opening).permit(permitted)
      attrs[:closes_on] = nil if params.dig(:job_opening, :open_until_filled) == "1"
      attrs
    end

    def load_form_options
      @teams        = @current_company.teams.active.order(:name)
      @departments  = @current_company.departments.active.order(:name)
      @managers     = @current_company.company_memberships.active.team_manager.includes(:user, :team)
                                      .select(&:user).sort_by(&:display_name)
      @hiring_needs = @current_company.hiring_needs.includes(:review_cycle).order(created_at: :desc)
      @application_counts = if @opening.persisted?
                              JobApplication.kept.where(job_opening_id: @opening.id).group(:stage).count
                            else
                              {}
                            end
    end

    # ── Board ───────────────────────────────────────────────────

    def load_board(opening)
      @opening = opening
      base = visible_applications.where(job_opening_id: opening&.id)

      @sources = JobApplication::SOURCES
      @source  = @sources.key?(params[:source]) ? params[:source] : nil
      @query   = params[:q].to_s.strip

      filtered = base
      filtered = filtered.where(source: @source) if @source
      @studios = opening ? opening.available_teams.to_a : []
      @team_id = @studios.find { |t| t.id == params[:team_id] }&.id
      filtered = filtered.where(team_id: @team_id) if @team_id
      if @query.present?
        q = "%#{ActiveRecord::Base.sanitize_sql_like(@query.downcase)}%"
        filtered = filtered.joins(:candidate).where(
          "lower(candidates.first_name || ' ' || candidates.last_name) LIKE :q OR lower(candidates.email) LIKE :q", q: q
        )
      end

      @columns = JobApplication::ACTIVE_STAGES.index_with { [] }
      filtered.active_stages.includes(:candidate, :team).order(stage_changed_at: :asc).each do |app|
        @columns[app.stage] << app
      end
      @closed_counts = base.closed_stages.group(:stage).count

      open_ids = @current_company.job_openings.open.pluck(:id)
      tab_openings = @current_company.job_openings.where(id: open_ids + [opening&.id].compact).ordered_for_status("open")
      active_counts = JobApplication.kept.active_stages.where(company_id: @current_company.id)
                                    .group(:job_opening_id).count
      @tabs = tab_openings.map { |o| [o, active_counts[o.id].to_i] }
      @general_count = active_counts[nil].to_i
    end
  end
end
