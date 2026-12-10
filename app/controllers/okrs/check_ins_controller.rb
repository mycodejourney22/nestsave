module Okrs
  class CheckInsController < BaseController
    def create
      objective  = visible_objectives.find(params[:objective_id])
      key_result = objective.key_results.find(params[:key_result_id])
      authorize KeyResultCheckIn.new(key_result: key_result, company: @current_company)

      p = params.fetch(:check_in, {}).permit(:value, :completed, :confidence, :note)
      result = CheckInService.call(key_result: key_result, user: current_user, membership: @current_membership,
                                   value: p[:value], completed: p[:completed], confidence: p[:confidence], note: p[:note])
      if result.success?
        redirect_to okrs_objective_path(@current_company.slug, objective, anchor: "kr-#{key_result.id}"), notice: "Check-in saved."
      else
        redirect_to okrs_objective_path(@current_company.slug, objective, anchor: "kr-#{key_result.id}"), alert: result.error
      end
    end
  end
end
