# Access rules (CVs are personal data):
#   hr_admin / super_admin - every application in their company
#   team_manager           - read-only, applications for openings in their own team
#                            that are shortlisted, interviewing, on hold or at offer;
#                            never general applications; may add notes and feedback
#   employee               - nothing
class JobApplicationPolicy < ApplicationPolicy
  def self.visible_to(membership)
    return JobApplication.none unless membership

    base = JobApplication.kept.where(company_id: membership.company_id)

    if membership.hr_or_above?
      base
    elsif membership.team_manager? && membership.team_id.present?
      base.joins(:job_opening)
          .where(job_openings: { team_id: membership.team_id, deleted_at: nil })
          .where(stage: JobApplication::MANAGER_STAGES)
    else
      JobApplication.none
    end
  end

  def index? = team_manager_or_above?
  def show?  = visible?
  def cv?    = visible?
  def add_note? = visible?

  def update?     = hr_action?
  def move_stage? = hr_action?
  def rate?       = hr_action?
  def destroy?    = hr_action?
  def schedule_interview? = hr_action?
  def convert_to_employee? = hr_action? # "Hired only" is enforced by ConvertToEmployeeService

  private

  def hr_action?
    hr_or_above? && !record.deleted?
  end

  def visible?
    return false if record.deleted?
    m = current_membership
    return false unless m
    return true if m.hr_or_above?
    m.team_manager? && m.team_id.present? &&
      record.job_opening.present? && !record.job_opening.deleted? &&
      record.job_opening.team_id == m.team_id &&
      JobApplication::MANAGER_STAGES.include?(record.stage)
  end
end
