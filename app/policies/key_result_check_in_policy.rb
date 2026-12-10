# Check-ins: the objective's owner (any super admin for company objectives),
# on active objectives in an open period.
class KeyResultCheckInPolicy < ApplicationPolicy
  def create?
    ObjectivePolicy.new(user, record.key_result.objective).check_in?
  end
end
