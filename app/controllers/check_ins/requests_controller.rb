module CheckIns
  # "Ask for a check-in": tells my manager, at most once every 7 days.
  class RequestsController < BaseController
    def create
      authorize @current_company, :request_one?, policy_class: CheckInPolicy
      result = RequestService.call(membership: @current_membership, user: current_user)
      if result.success?
        redirect_to check_ins_root_path(@current_company.slug),
                    notice: "#{result.value&.display_name || 'HR'} has been asked for a check-in."
      else
        redirect_to check_ins_root_path(@current_company.slug), alert: result.error
      end
    end
  end
end
