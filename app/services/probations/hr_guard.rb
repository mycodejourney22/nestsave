module Probations
  # Shared check for HR-only actions: HR admin or super admin in the
  # probation's company (the effective membership, so "View as" applies),
  # and never on their own probation.
  module HRGuard
    module_function

    def error_for(user, probation)
      membership = CompanyMembership.effective_for(user, probation.company)
      return "Only HR can do this" unless membership&.hr_or_above?
      return "You can't act on your own probation" if probation.employee_profile.company_membership.user_id == user.id
      nil
    end
  end
end
