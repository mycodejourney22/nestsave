module Manager
  # Confidential: team managers reviewing their own team's employees.
  # HR use the admin screens instead.
  class PerformanceReviewsController < ApplicationController
    include PerformanceReviewForm

    before_action :require_team_manager_role!
    before_action :set_review, only: [:edit, :update, :submit]

    def index
      @reviews = visible_reviews
                   .joins(:review_cycle)
                   .where(review_cycles: { status: "open", deleted_at: nil })
                   .includes(:review_cycle, employee_profile: [:team, { company_membership: :user }])
                   .order("review_cycles.manager_due_on ASC")
      @pending   = @reviews.select { |r| r.not_started? || r.draft? }
      @completed = @reviews.select { |r| r.submitted? || r.signed_off? }
    end

    def edit
      authorize @review, :show?
      @editable = policy(@review).edit?
      load_form_context
    end

    def update = save_review_draft
    def submit = submit_review

    private

    def require_team_manager_role!
      return if @current_membership&.team_manager?
      if @current_membership&.hr_or_above?
        redirect_to admin_review_cycles_path(@current_company.slug)
      else
        redirect_to root_path, alert: "Access denied."
      end
    end

    def set_review
      @review = visible_reviews.includes(:scores, :review_cycle, employee_profile: [:team, { company_membership: :user }])
                               .find(params[:id])
    end

    def review_edit_path         = edit_manager_performance_review_path(@current_company.slug, @review)
    def review_after_submit_path = manager_performance_reviews_path(@current_company.slug)
    def self_assessment_link(sa) = manager_self_assessment_path(@current_company.slug, sa)
  end
end
