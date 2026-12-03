# Candidate records (personal data): HR only.
class CandidatePolicy < ApplicationPolicy
  def index?       = hr_or_above?
  def show?        = hr_or_above?
  def create?      = hr_or_above?
  def new?         = create?
  def update?      = hr_or_above?
  def edit?        = update?
  def destroy?     = hr_or_above?
  def check_email? = hr_or_above?
end
