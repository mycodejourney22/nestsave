module Manager
  # Confidential: team managers reviewing their own team's new starters.
  # HR use the admin probation screens instead.
  class ProbationReviewsController < ApplicationController
    include ProbationReviewForm

    before_action :require_team_manager_role!
    before_action :set_probation_review, only: [:edit, :update, :submit]

    def index
      reviews = visible_probation_reviews
                  .joins(:probation).merge(Probation.kept)
                  .includes(:probation, employee_profile: [:team, { company_membership: :user }])
                  .order(:due_on).to_a
      open = reviews.select { |r| r.unfinished? && r.probation.open? }
      @due       = open.select { |r| r.window_open? }
      @upcoming  = open.reject { |r| r.window_open? }
      @submitted = reviews.select(&:submitted?).sort_by(&:submitted_at).reverse.first(20)
    end

    def edit
      authorize @review, :show?
      @editable = policy(@review).edit?
      load_probation_form_context
    end

    def update = save_probation_review_draft
    def submit = submit_probation_review

    private

    def require_team_manager_role!
      return if @current_membership&.team_manager?
      if @current_membership&.hr_or_above?
        redirect_to admin_probations_path(@current_company.slug)
      else
        redirect_to root_path, alert: "Access denied."
      end
    end

    def probation_review_edit_path         = edit_manager_probation_review_path(@current_company.slug, @review)
    def probation_review_after_submit_path = manager_probation_reviews_path(@current_company.slug)
  end
end
