module Okrs
  class ObjectivesController < BaseController
    TABS = %w[company mine].freeze

    before_action :set_period, only: [:index, :new, :create]
    before_action :set_objective, except: [:index, :new, :create]

    def index
      authorize Objective.new(company: @current_company)
      @tab = params[:tab].presence_in(TABS) || "company"
      @tab = "company" if @current_membership.super_admin? && @tab == "mine"
      return unless @period

      scope = visible_objectives.where(okr_period_id: @period.id)
                                .includes(:key_results, :okr_period, :parent_objective, owner_membership: [:user, :team])
                                .ordered
      @company_objectives = scope.company.to_a.sort_by { |o| [o.draft? ? 1 : 0, o.position, o.created_at] }
      @my_objectives      = scope.individual.where(owner_membership_id: @current_membership.id).to_a
      @supporting_counts  = visible_objectives.individual.where(okr_period_id: @period.id)
                                              .where.not(parent_objective_id: nil).group(:parent_objective_id).count
      load_stats if @current_membership.super_admin?
    end

    def show
      authorize @objective
      @key_results = @objective.key_results.includes(check_ins: { membership: :user }).to_a
      @history     = KeyResultCheckIn.where(key_result_id: @key_results.map(&:id))
                                     .includes(:key_result, membership: :user)
                                     .order(created_at: :desc).limit(20)
      @supporting  = visible_objectives.individual.where(parent_objective_id: @objective.id)
                                       .includes(owner_membership: [:user, :team]).ordered if @objective.company?
    end

    def new
      @objective = Objective.new(company: @current_company, okr_period: @period, level: level_for_role)
      authorize @objective
      return redirect_to(okrs_root_path(@current_company.slug), alert: "Create a period first.") unless @period
      load_form_options
    end

    def create
      authorize Objective.new(company: @current_company)
      @objective = Objective.new(level: level_for_role)
      result = SaveObjectiveService.call(objective: @objective, membership: @current_membership,
                                         user: current_user, params: objective_params)
      return render_form(result.error, :new) if result.failure?

      activate_if_requested("Objective saved.")
    end

    def edit
      authorize @objective
      load_form_options
    end

    def update
      authorize @objective
      result = SaveObjectiveService.call(objective: @objective, membership: @current_membership,
                                         user: current_user, params: objective_params)
      return render_form(result.error, :edit) if result.failure?

      activate_if_requested("Objective saved.")
    end

    def destroy
      authorize @objective
      @objective.soft_delete!
      redirect_to okrs_root_path(@current_company.slug, period_id: @objective.okr_period_id, tab: tab_for(@objective)),
                  notice: "Draft deleted."
    end

    def activate
      authorize @objective
      result = ActivateObjectiveService.call(objective: @objective, user: current_user)
      redirect_back_to_objective result, "Objective activated."
    end

    def complete
      authorize @objective
      redirect_back_to_objective CompleteObjectiveService.call(objective: @objective, user: current_user), "Objective marked complete."
    end

    def cancel
      authorize @objective
      redirect_back_to_objective CancelObjectiveService.call(objective: @objective, user: current_user), "Objective cancelled."
    end

    private

    def set_objective
      @objective = visible_objectives.includes(:okr_period, :parent_objective, owner_membership: [:user, :team]).find(params[:id])
    end

    def objective_params
      params.fetch(:objective, {}).permit(
        :title, :description, :okr_period_id, :parent_objective_id,
        key_results: [:id, :title, :metric_type, :start_value, :target_value, :unit, :_destroy]
      )
    end

    def activate_if_requested(notice)
      if params[:activate].present?
        result = ActivateObjectiveService.call(objective: @objective, user: current_user)
        return redirect_to(edit_okrs_objective_path(@current_company.slug, @objective), alert: "Saved as a draft. #{result.error}") if result.failure?
        notice = "Objective activated."
      end
      redirect_to okrs_objective_path(@current_company.slug, @objective), notice: notice
    end

    def redirect_back_to_objective(result, notice)
      if result.success?
        redirect_to okrs_objective_path(@current_company.slug, @objective), notice: notice
      else
        redirect_to okrs_objective_path(@current_company.slug, @objective), alert: result.error
      end
    end

    def render_form(error, template)
      flash.now[:alert] = error
      @objective.okr_period ||= company_periods.find_by(id: objective_params[:okr_period_id]) || @period
      load_form_options
      render template, status: :unprocessable_entity
    end

    def load_form_options
      @form_periods = company_periods.where(status: "open").order(starts_on: :desc).to_a
      @form_periods |= [@objective.okr_period].compact
      @parent_options = if @objective.company? || @current_membership.super_admin?
                          []
                        else
                          Objective.kept.company.active.where(company_id: @current_company.id,
                                                              okr_period_id: @form_periods.map(&:id))
                                   .order(:position, :created_at).to_a
                        end
      @owner_objective_count = if @objective.okr_period
                                 Objective.kept.where(owner_membership_id: @current_membership.id, okr_period_id: @objective.okr_period_id)
                                          .where.not(status: "cancelled").where.not(id: @objective.id).count
                               else
                                 0
                               end
    end

    def level_for_role = @current_membership.super_admin? ? "company" : "individual"

    def tab_for(objective) = objective.company? ? "company" : "mine"

    def load_stats
      company_objs = @company_objectives.select(&:active?)
      period_objs  = Objective.kept.where(company_id: @current_company.id, okr_period_id: @period.id, status: "active")
      krs = KeyResult.kept.where(objective_id: period_objs.select(:id))
      off = krs.off_track
      people = @current_company.company_memberships.active.where(role: Objective::INDIVIDUAL_ROLES)
      with_okrs = period_objs.individual.where(owner_membership_id: people.select(:id)).distinct.count(:owner_membership_id)
      last_off  = KeyResultCheckIn.where(key_result_id: off.select(:id)).maximum(:created_at)

      @stats = {
        company_progress: company_objs.any? ? (company_objs.sum(&:progress) / company_objs.size).round : 0,
        people_with_okrs: with_okrs,
        people_total:     people.count,
        hr_count:         people.hr_admin.count,
        manager_count:    people.team_manager.count,
        at_risk:          krs.at_risk.count,
        off_track:        off.count,
        last_off_check_in: last_off
      }
    end
  end
end
