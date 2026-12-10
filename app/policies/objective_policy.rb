# OKR access rules:
#   super_admin   - every objective in the company (drafts included); edits
#                   company objectives; others' individual ones are read-only
#   hr_admin /
#   team_manager  - active and completed company objectives, plus their own
#                   individual objectives (never anyone else's)
#   employee      - nothing
# While a super admin previews another role ("View as"), OKRs are view-only.
class ObjectivePolicy < ApplicationPolicy
  def self.visible_to(membership)
    return Objective.none unless membership&.team_manager_or_above?

    base = Objective.kept.where(company_id: membership.company_id)
    return base if membership.super_admin?

    base.where(level: "company", status: %w[active completed])
        .or(base.where(level: "individual", owner_membership_id: membership.id))
  end

  def index? = team_manager_or_above?

  def show?
    m = current_membership
    return false unless m&.team_manager_or_above? && record.company_id == m.company_id && !record.deleted?
    return true if m.super_admin?
    if record.company?
      record.active? || record.completed?
    else
      own?
    end
  end

  # Level comes from the role: super admin -> company, HR/manager -> individual.
  def create? = team_manager_or_above? && !preview?
  def new?    = create?

  def edit?
    return false if preview? || record.read_only? || !show?
    record.company? ? super_admin? : (own? && Objective::INDIVIDUAL_ROLES.include?(current_membership.role))
  end

  def update?   = edit?
  def activate? = edit? && record.draft?
  def complete? = edit? && record.active?
  def cancel?   = edit? && (record.active? || record.draft?)
  def destroy?  = edit? && record.draft?
  def check_in? = edit? && record.active?

  # Super admin only: the People tab and person pages.
  def people? = super_admin? && !preview?

  private

  def own?
    record.owner_membership_id == current_membership&.id
  end

  # The "View as" preview membership is a read-only copy.
  def preview?
    current_membership&.readonly? || false
  end
end
