# OKR periods: everyone with OKR access sees them; only the super admin
# creates, edits and closes them.
class OkrPeriodPolicy < ApplicationPolicy
  def index?  = team_manager_or_above?
  def show?   = team_manager_or_above? && record.company_id == current_membership.company_id
  def create? = super_admin?
  def new?    = create?
  def update? = super_admin? && record.open?
  def edit?   = update?
  def close?  = super_admin? && record.open?
end
