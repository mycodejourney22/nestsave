# Self-assessment emails. Employee emails are only ever about their own
# self-assessment and never mention the manager's performance review.
class SelfAssessmentMailer < ApplicationMailer
  def opened(user, self_assessment)
    setup(user, self_assessment)
    @url = absolute(SelfAssessments::Notifier.employee_link(self_assessment))
    mail to: user.email, subject: nestsave_subject("Your #{@cycle.name} self-assessment is open")
  end

  def reminder(user, self_assessment)
    setup(user, self_assessment)
    @url = absolute(SelfAssessments::Notifier.employee_link(self_assessment))
    mail to: user.email, subject: nestsave_subject("Reminder: your self-assessment is due #{@due}")
  end

  def reopened(user, self_assessment)
    setup(user, self_assessment)
    @note = self_assessment.reopen_note
    @url  = absolute(SelfAssessments::Notifier.employee_link(self_assessment))
    mail to: user.email, subject: nestsave_subject("Your self-assessment was sent back")
  end

  # To the employee's team manager.
  def submitted(user, self_assessment)
    setup(user, self_assessment)
    @name = self_assessment.full_name || "A team member"
    @url  = absolute(SelfAssessments::Notifier.manager_link(self_assessment))
    mail to: user.email, subject: nestsave_subject("#{@name} has submitted their self-assessment")
  end

  private

  def setup(user, self_assessment)
    @user  = user
    @cycle = self_assessment.review_cycle
    @due   = SelfAssessments::Notifier.date(@cycle.self_assessment_due_on)
  end

  def absolute(path)
    root_url.chomp("/") + path
  end
end
