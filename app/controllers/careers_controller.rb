# Public careers pages for one company. See CareersPublic for access rules.
class CareersController < ApplicationController
  include CareersPublic

  def index
    @openings = @current_company.job_openings.publicly_open.includes(:team).ordered_for_status("open")
  end

  def show
    @opening = find_public_opening!
  end

  def thanks
    @first_name = flash[:applicant_first_name]
    @role       = flash[:applicant_role]
  end

  def privacy; end
end
