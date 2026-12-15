# Changing a member's role or status: HR and super admins. Anything to do with
# a super admin (giving or removing the role, changing their status) is for
# super admins only, so HR can't take over the company or lock the owner out.
class CompanyMembershipPolicy < ApplicationPolicy
  # Call before assigning new attributes: it looks at the member's current role.
  def update? = hr_or_above? && (super_admin? || !record.super_admin?)

  def assign_role?(role) = update? && (super_admin? || role.to_s != "super_admin")
end
