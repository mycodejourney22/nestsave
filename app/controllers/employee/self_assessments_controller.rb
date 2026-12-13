module Employee
  # The employee's OWN self-assessment. Nothing here may load, link to or
  # mention the manager's performance review.
  class SelfAssessmentsController < ApplicationController
    before_action :require_employee!
    before_action :set_self_assessment, except: :index

    SECTIONS = SelfAssessment::Questions::SECTIONS
    STEPS    = SECTIONS.size

    def index
      own = SelfAssessmentPolicy.own_for(@current_membership)
              .where(company_id: @current_company.id)
              .joins(:review_cycle).where(review_cycles: { deleted_at: nil })
              .includes(:review_cycle)
              .order("review_cycles.period_end DESC")
      @current = own.where(review_cycles: { status: "open" }).first
      @past    = own.submitted.where.not(id: @current&.id).to_a
    end

    def edit
      authorize @self_assessment, :show_own?
      unless policy(@self_assessment).edit?
        return redirect_to employee_self_assessment_path(@current_company.slug, @self_assessment)
      end
      @step = step_param
      load_form
    end

    # Saves the current step as a draft, then moves to the step asked for.
    def update
      authorize @self_assessment, :update?
      @step  = step_param
      result = SelfAssessments::SaveDraftService.call(self_assessment: @self_assessment, user: current_user,
                                                       params: personal_params)
      if result.success?
        go_to = params[:go_to].presence ? params[:go_to].to_i.clamp(1, STEPS) : @step
        redirect_to edit_employee_self_assessment_path(@current_company.slug, @self_assessment, step: go_to),
                    notice: "Your answers are saved."
      else
        render_form_with_error(result.error)
      end
    end

    # The last step: sends the self-assessment and, if answered, the anonymous
    # company feedback, together.
    def submit
      authorize @self_assessment, :submit?
      @step = STEPS
      if personal_params.present?
        saved = SelfAssessments::SaveDraftService.call(self_assessment: @self_assessment, user: current_user,
                                                        params: personal_params)
        return render_form_with_error(saved.error) if saved.failure?
      end

      result = SelfAssessments::SubmitService.call(self_assessment: @self_assessment, user: current_user,
                                                    company_feedback: company_feedback_params)
      if result.success?
        redirect_to employee_self_assessment_path(@current_company.slug, @self_assessment),
                    notice: "Thank you. Your self-assessment has been submitted."
      else
        render_form_with_error(result.error)
      end
    end

    def show
      authorize @self_assessment, :show_own?
      if policy(@self_assessment).edit?
        redirect_to edit_employee_self_assessment_path(@current_company.slug, @self_assessment)
      end
    end

    private

    # Scoped to the company; the policy then allows only the employee's own.
    def set_self_assessment
      @self_assessment = SelfAssessment.kept.where(company_id: @current_company.id)
                                       .includes(:scores, :review_cycle, employee_profile: :company_membership)
                                       .find(params[:id])
    end

    def step_param
      params[:step].to_i.clamp(1, STEPS)
    end

    def load_form
      @section    = SECTIONS[@step - 1]
      @colleagues = EmployeeProfile.kept
                      .joins(company_membership: :user)
                      .where(company_memberships: { company_id: @current_company.id, status: "active", deleted_at: nil })
                      .where.not(id: @self_assessment.employee_profile_id)
                      .includes(company_membership: :user)
                      .sort_by { |p| p.full_name.to_s.downcase }
      @missing = @self_assessment.missing_for_submission if @step == STEPS
    end

    def personal_params
      @personal_params ||= params.fetch(:self_assessment, {})
        .permit(*SelfAssessment::PERSONAL_FIELDS,
                scores: PerformanceReview::CRITERION_KEYS.index_with { [:score, :comment] })
    end

    # Section 4. Only ever read in #submit; never saved as a draft.
    def company_feedback_params
      params.fetch(:company_feedback, {}).permit(*CompanyFeedbackResponse::FIELDS)
    end

    def render_form_with_error(message)
      flash.now[:alert] = message
      # Show the saved answers plus what they just typed, so nothing is lost.
      @self_assessment.reload
      @self_assessment.assign_attributes(personal_params.except(:scores).to_h)
      load_form
      @company_feedback = company_feedback_params.to_h
      render :edit, status: :unprocessable_entity
    end
  end
end
