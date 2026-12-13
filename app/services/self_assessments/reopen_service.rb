module SelfAssessments
  # HR sends a submitted self-assessment back to the employee as a draft, with
  # a note. The anonymous company feedback is untouched, and because
  # company_feedback_submitted stays true it can't be sent a second time.
  class ReopenService
    def self.call(self_assessment:, user:, note:)
      new(self_assessment, user, note).call
    end

    def initialize(self_assessment, user, note)
      @sa   = self_assessment
      @user = user
      @note = note.to_s.strip
    end

    def call
      membership = CompanyMembership.effective_for(@user, @sa.company)
      return Result.failure("Only HR can reopen self-assessments") unless membership&.hr_or_above?
      return Result.failure("Only submitted self-assessments can be reopened") unless @sa.submitted?
      return Result.failure("The review cycle is closed") unless @sa.review_cycle.open?
      return Result.failure("Add a note for the employee") if @note.blank?

      ActiveRecord::Base.transaction do
        @sa.update!(status: "draft", submitted_at: nil, reopened_at: Time.current,
                    reopened_by: @user.id, reopen_note: @note)
      end
      notify_employee
      Result.success(@sa)
    rescue => e
      Result.failure(e.message)
    end

    private

    def notify_employee
      user = @sa.employee_profile.user
      return unless user
      Notifier.deliver(user: user, company: @sa.company,
                       title: "Your self-assessment was sent back",
                       body:  "HR reopened your #{@sa.review_cycle.name} self-assessment: #{@note.truncate(120)}",
                       link:  Notifier.employee_link(@sa), event: "self_assessment_reopened")
      SelfAssessmentMailer.reopened(user, @sa).deliver_later
    end
  end
end
