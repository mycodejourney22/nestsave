# Job openings are managed by HR only. Managers see applications to their team
# only through their applications list (JobApplicationPolicy).
class JobOpeningPolicy < ApplicationPolicy
  def index?     = hr_or_above?
  def show?      = hr_or_above?
  def general?   = hr_or_above?
  def create?    = hr_or_above?
  def new?       = create?
  def update?    = hr_or_above?
  def edit?      = update?
  def preview?   = hr_or_above?
  def duplicate? = hr_or_above?
  def publish?   = hr_or_above? && record.draft?
  def close?     = hr_or_above? && record.open?
  def reopen?    = hr_or_above? && record.closed?
  def destroy?   = hr_or_above?
end
