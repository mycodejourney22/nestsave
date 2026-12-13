module SelfAssessments
  # Submits a self-assessment. In ONE transaction it:
  #   - checks the submit validations
  #   - marks the self-assessment submitted
  #   - if section 4 was answered and hasn't been sent before, writes ONE
  #     anonymous company_feedback_responses row and sets the flag
  # If either write fails, both roll back.
  #
  # The anonymous row copies nothing that identifies the employee: only the
  # cycle, the company and (for grouped totals) their team.
  class SubmitService
    def self.call(self_assessment:, user:, company_feedback: {})
      new(self_assessment, user, company_feedback).call
    end

    def initialize(self_assessment, user, company_feedback)
      @sa       = self_assessment
      @user     = user
      @feedback = CompanyFeedbackResponse.clean(company_feedback || {})
    end

    def call
      return Result.failure("This self-assessment can no longer be submitted") unless @sa.editable?
      return Result.failure("You can only submit your own self-assessment") unless own?

      @sa.recalculate_overall_self_score!
      return Result.failure(@sa.errors.full_messages.to_sentence) unless @sa.valid?(:submit)

      response = build_feedback
      if response && !response.valid?
        return Result.failure("Company feedback: #{response.errors.full_messages.to_sentence}")
      end

      ActiveRecord::Base.transaction do
        response&.save!
        @sa.assign_attributes(status: "submitted", submitted_at: Time.current)
        @sa.company_feedback_submitted = true if response
        @sa.save!(context: :submit)
      end
      notify_manager
      Result.success(@sa)
    rescue ActiveRecord::RecordInvalid => e
      # Messages only: never the submitted values.
      Result.failure(e.record.errors.full_messages.to_sentence)
    rescue => e
      Rails.logger.error("[self_assessments] submit failed for #{@sa.id}: #{e.class}")
      Result.failure("Something went wrong and nothing was submitted. Please try again.")
    end

    private

    def own?
      @sa.employee_profile.company_membership.user_id == @user.id
    end

    # Only the first time, and only when something was answered.
    def build_feedback
      return nil if @sa.company_feedback_submitted?
      return nil unless CompanyFeedbackResponse.answered?(@feedback)
      CompanyFeedbackResponse.new(@feedback.merge("review_cycle_id" => @sa.review_cycle_id,
                                                  "company_id"      => @sa.company_id,
                                                  "team_id"         => @sa.employee_profile.team_id))
    end

    def notify_manager
      manager = Notifier.team_manager_for(@sa)
      return unless manager
      name = @sa.full_name || "A team member"
      Notifier.deliver(user: manager, company: @sa.company,
                       title: "#{name} has submitted their self-assessment",
                       body:  "#{@sa.review_cycle.name}: read it before you write your review.",
                       link:  Notifier.manager_link(@sa), event: "self_assessment_submitted")
      SelfAssessmentMailer.submitted(manager, @sa).deliver_later
    end
  end
end
