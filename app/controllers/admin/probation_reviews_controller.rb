module Admin
  # Confidential: HR only. HR reads every probation review, writes the ones
  # nobody else can (no team manager, or the new starter is a manager or HR),
  # and can mark them read, send them back or chase the reviewer.
  class ProbationReviewsController < ApplicationController
    include ProbationReviewForm

    before_action :require_hr!
    before_action :set_probation_review

    def show
      authorize @review
      load_probation_form_context
    end

    def edit
      authorize @review
      @editable = true
      load_probation_form_context
    end

    def update = save_probation_review_draft
    def submit = submit_probation_review

    def acknowledge
      authorize @review
      result = Probations::AcknowledgeService.call(review: @review, user: current_user)
      redirect_after_action result, "Marked as read."
    end

    def reopen
      authorize @review
      result = Probations::ReopenService.call(review: @review, user: current_user, note: params[:note])
      redirect_after_action result, "Review sent back to the reviewer."
    end

    def remind
      authorize @review
      result = Probations::RemindService.call(review: @review, user: current_user)
      redirect_after_action result, "Reminder sent."
    end

    private

    def probation_review_edit_path         = edit_admin_probation_review_path(@current_company.slug, @review)
    def probation_review_after_submit_path = admin_probation_path(@current_company.slug, @review.probation_id)

    def redirect_after_action(result, notice)
      target = case params[:return_to]
               when "index"     then admin_probations_path(@current_company.slug, tab: params[:tab].presence)
               when "probation" then admin_probation_path(@current_company.slug, @review.probation_id)
               else                  admin_probation_review_path(@current_company.slug, @review)
               end
      if result.success?
        redirect_to target, notice: notice
      else
        redirect_to target, alert: result.error
      end
    end
  end
end
