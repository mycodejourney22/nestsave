module Admin
  # Careers page on/off, intro text and retention. Shown as a card on Job openings
  # (the app has no company settings page yet).
  class CareersSettingsController < ApplicationController
    before_action :require_hr!

    def update
      authorize JobOpening.new(company: @current_company), :index?
      if @current_company.update(settings_params)
        redirect_to admin_job_openings_path(@current_company.slug), notice: "Careers settings saved."
      else
        redirect_to admin_job_openings_path(@current_company.slug, settings: 1),
                    alert: @current_company.errors.full_messages.to_sentence
      end
    end

    private

    def settings_params
      params.require(:company).permit(:careers_page_enabled, :careers_intro, :candidate_retention_months)
    end
  end
end
