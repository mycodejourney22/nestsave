# Confidential. Access rules:
#   hr_admin / super_admin  - every review in the company except their own
#   team_manager            - reviews of `employee`-role staff in their own team
#   employee                - nothing
# Nobody can open, edit or sign off a review of themselves.
class PerformanceReviewPolicy < ApplicationPolicy
  # Reviews visible to a membership, always scoped to its company.
  def self.visible_to(membership)
    return PerformanceReview.none unless membership

    base = PerformanceReview.kept.where(company_id: membership.company_id)
    own  = membership.employee_profile&.id

    if membership.hr_or_above?
      own ? base.where.not(employee_profile_id: own) : base
    elsif membership.team_manager? && membership.team_id.present?
      base.joins(employee_profile: :company_membership)
          .where(employee_profiles: { team_id: membership.team_id })
          .where(company_memberships: { role: "employee" })
    else
      PerformanceReview.none
    end
  end

  def show?
    return false if own_review?
    hr_or_above? || manager_of_employee?
  end

  def edit?
    return false if own_review? || !record.editable?
    case record.reviewer_role
    when :team_manager then manager_of_employee?
    when :hr           then hr_or_above?
    end || false
  end

  def update? = edit?
  def submit? = edit?

  def sign_off?         = hr_action? && record.submitted?
  def reopen?           = hr_action? && record.submitted?
  def update_follow_up? = hr_action? && record.signed_off?
  def remind?           = hr_action? && record.editable?

  private

  def hr_action?
    hr_or_above? && !own_review?
  end

  def own_review?
    record.employee_profile&.company_membership&.user_id == user.id
  end

  def manager_of_employee?
    m = current_membership
    return false unless m&.team_manager? && m.team_id.present?
    record.reviewer_role == :team_manager &&
      record.employee_profile&.team_id == m.team_id
  end
end
