class ApplicationNotePolicy < ApplicationPolicy
  def create?  = JobApplicationPolicy.new(user, record.job_application).add_note?
  def destroy? = JobApplicationPolicy.new(user, record.job_application).update? || record.author_id == user.id && create?

  private

  def current_membership
    @current_membership ||= CompanyMembership.effective_for(user, record.job_application.company)
  end
end
