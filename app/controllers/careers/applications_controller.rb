module Careers
  # The public application form: for one opening, or a general application
  # (no :opening_slug). A filled-in honeypot is dropped silently.
  class ApplicationsController < ApplicationController
    include CareersPublic

    HONEYPOT = :company_website

    before_action :set_opening

    def new
      @form = {}
    end

    def create
      if params[HONEYPOT].present?
        Rails.logger.info("[careers] honeypot submission dropped for #{@current_company.slug}")
        return redirect_to careers_thanks_path(@current_company.slug)
      end

      form = params.fetch(:application, {})
      cv   = form[:cv]
      cv   = nil unless cv.is_a?(ActionDispatch::Http::UploadedFile)

      result = Recruitment::SubmitApplicationService.call(
        company: @current_company, opening: @opening,
        params: application_params, cv: cv, consent: form[:consent]
      )

      if result.success?
        flash[:applicant_first_name] = result.value.candidate.first_name
        flash[:applicant_role]       = @opening&.title
        redirect_to careers_thanks_path(@current_company.slug)
      else
        @errors = Array(result.error)
        @form   = application_params.to_h.merge("consent" => form[:consent])
        render :new, status: :unprocessable_entity
      end
    end

    private

    def set_opening
      @opening = params[:opening_slug].present? ? find_public_opening! : nil
    end

    def application_params
      params.fetch(:application, {}).permit(:first_name, :last_name, :email, :phone, :linkedin_url, :cover_letter, :team_id)
    end
  end
end
