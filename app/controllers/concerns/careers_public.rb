# Public careers pages: no login, no signed-in-only callbacks (bell, membership).
# Each company's pages exist only when it has turned its careers page on.
module CareersPublic
  extend ActiveSupport::Concern

  included do
    layout "landing"

    skip_before_action :authenticate_user!
    skip_before_action :set_current_membership
    skip_before_action :load_bell_data

    before_action :require_careers_page!
  end

  private

  def require_careers_page!
    render_not_found unless @current_company.careers_page_enabled?
  end

  # Open, not past its closing date, in this company. Anything else is a 404.
  def find_public_opening!
    @current_company.job_openings.publicly_open.find_by!(slug: params[:opening_slug])
  end

  def not_found
    render_not_found
  end

  def render_not_found
    render file: Rails.public_path.join("404.html"), status: :not_found, layout: false
  end
end
