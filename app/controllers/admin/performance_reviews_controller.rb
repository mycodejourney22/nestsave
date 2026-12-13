module Admin
  # Confidential: HR only. HR views and signs off every review, and writes the
  # reviews of team managers and other HR staff. Nobody can open their own review.
  class PerformanceReviewsController < ApplicationController
    include PerformanceReviewForm

    before_action :require_hr!
    before_action :set_review

    def show
      authorize @review
      @previous_review = @review.previous_review
    end

    def edit
      authorize @review
      @editable = true
      load_form_context
    end

    def update = save_review_draft
    def submit = submit_review

    def sign_off
      authorize @review
      result = PerformanceReviews::SignOffService.call(review: @review, user: current_user)
      redirect_back_to_review result, "Review signed off."
    end

    def reopen
      authorize @review
      result = PerformanceReviews::ReopenService.call(review: @review, user: current_user, note: params[:note])
      redirect_back_to_review result, "Review sent back to the reviewer."
    end

    def update_follow_up
      authorize @review
      if @review.update(follow_up: params.dig(:performance_review, :follow_up))
        redirect_to admin_performance_review_path(@current_company.slug, @review), notice: "Follow-up saved."
      else
        redirect_to admin_performance_review_path(@current_company.slug, @review),
                    alert: @review.errors.full_messages.to_sentence
      end
    end

    def remind
      authorize @review
      result = PerformanceReviews::RemindService.call(review: @review, user: current_user)
      if result.success?
        redirect_to admin_review_cycle_path(@current_company.slug, @review.review_cycle_id), notice: "Reminder sent."
      else
        redirect_to admin_review_cycle_path(@current_company.slug, @review.review_cycle_id), alert: result.error
      end
    end

    private

    def set_review
      @review = visible_reviews.includes(:scores, :review_cycle, employee_profile: [:team, { company_membership: :user }])
                               .find(params[:id])
    end

    def review_edit_path        = edit_admin_performance_review_path(@current_company.slug, @review)
    def review_after_submit_path = admin_review_cycle_path(@current_company.slug, @review.review_cycle_id)
    def self_assessment_link(sa) = admin_self_assessment_path(@current_company.slug, sa)

    def redirect_back_to_review(result, notice)
      if result.success?
        redirect_to admin_performance_review_path(@current_company.slug, @review), notice: notice
      else
        redirect_to admin_performance_review_path(@current_company.slug, @review), alert: result.error
      end
    end
  end
end
