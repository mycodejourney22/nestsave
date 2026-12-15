module Organisation
  # The organogram. Open to every member, so the view only gets OrgChart::Persons.
  class ChartController < ApplicationController
    before_action :require_employee!

    def show
      authorize @current_company, policy_class: OrgChartPolicy
      @line  = OrgChart::MyLine.new(@current_membership, @current_company)
      @chart = @line.chart
      @me    = @line.me
    end
  end
end
