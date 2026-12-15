module Admin
  # HR's exceptions to the organogram. Display only: nothing here changes a
  # role, a team, or who approves leave and writes reviews.
  class ReportingLinesController < ApplicationController
    before_action :require_employee!

    def index
      authorize @current_company, policy_class: ReportingLinePolicy
      load_review
    end

    def update
      authorize @current_company, policy_class: ReportingLinePolicy
      membership = @current_company.company_memberships.active.find(params[:id])
      result = OrgChart::SetReportingLineService.call(
        membership:    membership,
        reports_to_id: params.dig(:reporting_line, :reports_to_id)
      )

      if result.success?
        redirect_to admin_reporting_lines_path(@current_company.slug), notice: "Reporting line saved."
      else
        # Shown in the person's own row.
        @error_id = membership.id
        @error    = result.error
        load_review
        render :index, status: :unprocessable_entity
      end
    end

    def set_owner
      authorize @current_company, policy_class: ReportingLinePolicy
      result = OrgChart::SetOwnerService.call(company: @current_company, membership_id: params[:owner_membership_id])
      flash_message = result.success? ? { notice: "Owner saved." } : { alert: result.error }
      redirect_to admin_reporting_lines_path(@current_company.slug), **flash_message
    end

    private

    def load_review
      @review = OrgChart::Review.new(@current_company)
    end
  end
end
