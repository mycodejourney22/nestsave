# Shared save-draft / submit handling for the probation review form, used by
# Admin::ProbationReviewsController (HR writing a review) and
# Manager::ProbationReviewsController (managers reviewing their team).
module ProbationReviewForm
  extend ActiveSupport::Concern

  private

  # Probation reviews this membership may see. Always scoped to @current_company.
  def visible_probation_reviews
    ProbationReviewPolicy.visible_to(@current_membership).where(company_id: @current_company.id)
  end

  def set_probation_review
    @review = visible_probation_reviews
                .includes(:reviewer, probation: [:reviews, :extensions], employee_profile: [:team, { company_membership: :user }])
                .find(params[:id])
  end

  def probation_review_params
    params.fetch(:probation_review, {})
          .permit(:progress, :going_well, :concerns, :support_actions,
                  :recommendation, :recommended_extension_months, :justification,
                  ratings: ProbationReview::CRITERION_KEYS)
  end

  def load_probation_form_context
    @probation       = @review.probation
    @profile         = @review.employee_profile
    @earlier_reviews = @probation.reviews.select { |r| r.submitted? && r.month_number < @review.month_number }
                                 .sort_by(&:month_number).reverse
  end

  def save_probation_review_draft
    authorize @review, :update?
    result = Probations::SaveDraftService.call(review: @review, user: current_user, params: probation_review_params)
    if result.success?
      redirect_to probation_review_edit_path, notice: "Draft saved."
    else
      render_probation_form_with_error(result.error)
    end
  end

  def submit_probation_review
    authorize @review, :submit?
    saved = Probations::SaveDraftService.call(review: @review, user: current_user, params: probation_review_params)
    return render_probation_form_with_error(saved.error) if saved.failure?

    result = Probations::SubmitService.call(review: @review, user: current_user)
    if result.success?
      redirect_to probation_review_after_submit_path, notice: "Review submitted to HR."
    else
      render_probation_form_with_error(result.error)
    end
  end

  def render_probation_form_with_error(message)
    flash.now[:alert] = message
    load_probation_form_context
    @editable = policy(@review).edit?
    render :edit, status: :unprocessable_entity
  end
end
