module Admin
  class HiringNeedsController < ApplicationController
    before_action :require_hr!
    before_action :set_cycle

    def create
      authorize @cycle, :manage_hiring_needs?
      team = @current_company.teams.find_by(id: need_params[:team_id]) if need_params[:team_id].present?
      need = @cycle.hiring_needs.new(need_params.except(:team_id).merge(
        company: @current_company, team: team, created_by: current_user.id
      ))
      if need.save
        redirect_to admin_review_cycle_path(@current_company.slug, @cycle), notice: "Hiring need added."
      else
        redirect_to admin_review_cycle_path(@current_company.slug, @cycle), alert: need.errors.full_messages.to_sentence
      end
    end

    def destroy
      authorize @cycle, :manage_hiring_needs?
      @cycle.hiring_needs.where(company_id: @current_company.id).find(params[:id]).destroy!
      redirect_to admin_review_cycle_path(@current_company.slug, @cycle), notice: "Hiring need removed."
    end

    private

    def set_cycle
      @cycle = ReviewCycle.kept.where(company_id: @current_company.id).find(params[:review_cycle_id])
    end

    def need_params
      params.require(:hiring_need).permit(:role_title, :reason, :team_id, :notes)
    end
  end
end
