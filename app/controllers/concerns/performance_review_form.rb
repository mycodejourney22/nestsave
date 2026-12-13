# Shared save-draft / submit handling for the review form, used by both
# Admin::PerformanceReviewsController (HR reviewing managers and HR) and
# Manager::PerformanceReviewsController (managers reviewing their team).
module PerformanceReviewForm
  extend ActiveSupport::Concern

  private

  # Reviews this membership may see. Always scoped to @current_company.
  def visible_reviews
    PerformanceReviewPolicy.visible_to(@current_membership)
                           .where(company_id: @current_company.id)
  end

  def review_form_params
    params.fetch(:performance_review, {})
          .permit(:strengths, :weaknesses, :recommendation, :training_needed, :justification,
                  scores: PerformanceReview::CRITERION_KEYS)
  end

  def load_form_context
    @previous_review = @review.previous_review
    @profile         = @review.employee_profile
    load_self_assessment
  end

  # The employee's submitted self-assessment for the same cycle, if the
  # reviewer may read it. Shown as muted "Self: 4" scores and a link.
  def load_self_assessment
    sa = SelfAssessmentPolicy.visible_to(@current_membership)
                             .where(company_id: @current_company.id, review_cycle_id: @review.review_cycle_id,
                                    employee_profile_id: @review.employee_profile_id)
                             .submitted.includes(:scores).first
    return unless sa
    @self_assessment     = sa
    @self_assessment_url = self_assessment_link(sa)
  end

  def save_review_draft
    authorize @review, :update?
    result = PerformanceReviews::SaveDraftService.call(review: @review, user: current_user, params: review_form_params)
    if result.success?
      redirect_to review_edit_path, notice: "Draft saved."
    else
      render_form_with_error(result.error)
    end
  end

  def submit_review
    authorize @review, :submit?
    saved = PerformanceReviews::SaveDraftService.call(review: @review, user: current_user, params: review_form_params)
    return render_form_with_error(saved.error) if saved.failure?

    result = PerformanceReviews::SubmitService.call(review: @review, user: current_user)
    if result.success?
      redirect_to review_after_submit_path, notice: "Review submitted to HR."
    else
      render_form_with_error(result.error)
    end
  end

  def render_form_with_error(message)
    flash.now[:alert] = message
    load_form_context
    @editable = policy(@review).edit?
    render :edit, status: :unprocessable_entity
  end
end
