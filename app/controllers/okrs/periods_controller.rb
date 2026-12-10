module Okrs
  # Super admin only (except the index, which lists periods for everyone).
  class PeriodsController < BaseController
    before_action :set_period_record, only: [:edit, :update, :close]

    def index
      authorize OkrPeriod.new(company: @current_company)
      @periods = company_periods.order(starts_on: :desc).to_a
      @counts  = Objective.kept.where(okr_period_id: @periods.map(&:id)).group(:okr_period_id, :level).count
    end

    def new
      @okr_period = case params[:preset]
                    when "quarter" then OkrPeriod.next_quarter(@current_company)
                    when "year"    then OkrPeriod.full_year(@current_company)
                    else OkrPeriod.new
                    end
      @okr_period.company = @current_company
      authorize @okr_period
    end

    def create
      @okr_period = OkrPeriod.new(period_params.merge(company: @current_company, created_by: current_user.id))
      authorize @okr_period
      if @okr_period.save
        redirect_to okrs_root_path(@current_company.slug, period_id: @okr_period.id), notice: "#{@okr_period.name} created."
      else
        render :new, status: :unprocessable_entity
      end
    end

    def edit
      authorize @okr_period
    end

    def update
      authorize @okr_period
      if @okr_period.update(period_params)
        redirect_to okrs_periods_path(@current_company.slug), notice: "Period updated."
      else
        render :edit, status: :unprocessable_entity
      end
    end

    def close
      authorize @okr_period
      result = ClosePeriodService.call(period: @okr_period, user: current_user)
      if result.success?
        redirect_to okrs_periods_path(@current_company.slug), notice: "#{@okr_period.name} closed. Its OKRs are now read-only."
      else
        redirect_to okrs_periods_path(@current_company.slug), alert: result.error
      end
    end

    private

    def set_period_record
      @okr_period = company_periods.find(params[:id])
    end

    def period_params
      params.require(:okr_period).permit(:name, :starts_on, :ends_on)
    end
  end
end
