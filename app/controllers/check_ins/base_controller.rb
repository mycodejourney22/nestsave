module CheckIns
  # Monthly check-ins. Open to every member; CheckInPolicy decides what each
  # person sees. While a super admin previews another role ("View as"),
  # check-ins are view-only.
  class BaseController < ApplicationController
    before_action :require_employee!
    helper_method :check_in_preview?

    private

    def check_in_preview? = @current_membership&.readonly? || false

    def with_people(scope)
      scope.includes(:company, manager_membership: :user, report_membership: :user)
    end
  end
end
