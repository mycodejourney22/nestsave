# HR schedules and edits interviews. An interviewer who is a manager can only
# record feedback on their own interviews, for applications they can see.
class InterviewPolicy < ApplicationPolicy
  def create?  = hr_or_above?
  def destroy? = hr_or_above?

  def update?
    return true if hr_or_above?
    record.interviewer_id == user.id &&
      JobApplicationPolicy.new(user, record.job_application).show?
  end

  private

  def current_membership
    @current_membership ||= CompanyMembership.effective_for(user, record.job_application.company)
  end
end
