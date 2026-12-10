# Confidential. Access rules:
#   hr_admin / super_admin  - every probation in the company except their own
#   team_manager / employee - no probation records (managers use ProbationReviewPolicy)
# Only HR starts, extends, decides or cancels a probation.
class ProbationPolicy < ApplicationPolicy
  # Probations visible to a membership, always scoped to its company.
  def self.visible_to(membership)
    return Probation.none unless membership&.hr_or_above?

    base = Probation.kept.where(company_id: membership.company_id)
    own  = membership.employee_profile&.id
    own ? base.where.not(employee_profile_id: own) : base
  end

  def index?  = hr_or_above?
  def create? = hr_or_above?
  def new?    = create?

  def show?
    return false unless record.is_a?(Probation)
    hr_or_above? && !own_probation?
  end

  def extend_probation? = show? && record.open? && record.months_left_to_extend.positive?
  def decide?           = show? && record.open?
  def cancel?           = show? && record.open?

  private

  def own_probation?
    record.employee_profile&.company_membership&.user_id == user.id
  end
end
