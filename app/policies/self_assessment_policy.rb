# Self-assessments. Access rules:
#   employee                - their own only (view; edit while the cycle is open
#                             and it isn't submitted)
#   team_manager            - submitted self-assessments of `employee`-role staff
#                             in their own team, sections 1, 2 and 5 only
#   hr_admin / super_admin  - every self-assessment in the company, every section
# Section 3 (feedback about the manager) is HR only. Company feedback is never
# reachable from a self-assessment at all.
class SelfAssessmentPolicy < ApplicationPolicy
  # The ones a manager or HR may open, always scoped to the membership's company.
  def self.visible_to(membership)
    return SelfAssessment.none unless membership

    base = SelfAssessment.kept.where(company_id: membership.company_id)
    if membership.hr_or_above?
      base
    elsif membership.team_manager? && membership.team_id.present?
      own = membership.employee_profile&.id
      scope = base.submitted
                  .joins(employee_profile: :company_membership)
                  .where(employee_profiles: { team_id: membership.team_id })
                  .where(company_memberships: { role: "employee" })
      own ? scope.where.not(employee_profile_id: own) : scope
    else
      SelfAssessment.none
    end
  end

  # The membership's own self-assessments.
  def self.own_for(membership)
    profile_id = membership&.employee_profile&.id
    return SelfAssessment.none unless profile_id
    SelfAssessment.kept.where(company_id: membership.company_id, employee_profile_id: profile_id)
  end

  def show?
    own? || hr_or_above? || manager_of_employee?
  end

  # Employee pages.
  def show_own? = own?
  def edit?     = own? && record.editable?
  def update?   = edit?
  def submit?   = edit?

  # Manager page: sections 1, 2 and 5 of their team's submitted ones.
  def manager_show? = manager_of_employee?

  # Admin page: every personal section, section 3 included.
  def admin_show?           = hr_or_above?
  def show_manager_section? = own? || hr_or_above?

  def reopen?
    hr_or_above? && record.submitted? && record.review_cycle.open?
  end

  private

  def own?
    record.employee_profile&.company_membership&.user_id == user.id &&
      current_membership&.employee_profile&.id == record.employee_profile_id
  end

  def manager_of_employee?
    m = current_membership
    return false unless m&.team_manager? && m.team_id.present?
    return false unless record.submitted?
    profile = record.employee_profile
    profile&.team_id == m.team_id &&
      profile.company_membership&.role == "employee" &&
      profile.company_membership&.user_id != user.id
  end
end
