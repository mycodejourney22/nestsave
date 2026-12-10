# Confidential. Access rules:
#   hr_admin / super_admin  - every probation review in the company except their own
#   team_manager            - reviews of `employee`-role staff in their own team
#   employee                - nothing, including their own probation
# Nobody can open or write a review of themselves. Managers, HR and anyone
# without an active team manager are reviewed by HR.
class ProbationReviewPolicy < ApplicationPolicy
  def self.visible_to(membership)
    return ProbationReview.none unless membership

    base = ProbationReview.kept.where(company_id: membership.company_id)
    own  = membership.employee_profile&.id

    if membership.hr_or_above?
      own ? base.where.not(employee_profile_id: own) : base
    elsif membership.team_manager? && membership.team_id.present?
      base.joins(employee_profile: :company_membership)
          .where(employee_profiles: { team_id: membership.team_id })
          .where(company_memberships: { role: "employee" })
          .where.not(employee_profile_id: own)
    else
      ProbationReview.none
    end
  end

  def show?
    return false if own_review?
    hr_or_above? || manager_of_employee?
  end

  # Writing: the expected reviewer, while the review is open.
  def edit?
    return false if own_review? || !record.editable?
    case Probations::Notifier.reviewer_role(record)
    when :team_manager then manager_of_employee?
    when :hr           then hr_or_above?
    end || false
  end

  def update? = edit?
  def submit? = edit?

  def acknowledge? = hr_action? && record.unread_by_hr?
  def reopen?      = hr_action? && record.submitted? && record.probation.open?
  def remind?      = hr_action? && record.unfinished? && record.probation.open?

  private

  def hr_action?
    hr_or_above? && !own_review?
  end

  def own_review?
    record.employee_profile&.company_membership&.user_id == user.id
  end

  # The team manager of an `employee`-role member of their own team.
  def manager_of_employee?
    m = current_membership
    return false unless m&.team_manager? && m.team_id.present?
    record.employee_profile&.team_id == m.team_id &&
      record.employee_profile&.company_membership&.role == "employee"
  end
end
