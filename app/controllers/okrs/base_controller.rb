module Okrs
  # OKRs: super admin, HR admins and team managers only. Employees are turned
  # away here, before Pundit. While a super admin previews another role
  # ("View as"), OKRs are view-only.
  class BaseController < ApplicationController
    before_action :require_team_manager!
    helper_method :okr_preview?

    private

    def okr_preview?
      @current_membership&.readonly? || false
    end

    def company_periods
      OkrPeriod.kept.where(company_id: @current_company.id)
    end

    # ?period_id= or the default (current) period.
    def set_period
      @periods = company_periods.order(starts_on: :desc, ends_on: :asc).to_a
      @period  = @periods.find { |p| p.id == params[:period_id] } || OkrPeriod.default_for(@current_company)
    end

    def visible_objectives
      ObjectivePolicy.visible_to(@current_membership).where(company_id: @current_company.id)
    end
  end
end
