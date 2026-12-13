# Review cycles are HR-only: managers never see company-wide totals.
class ReviewCyclePolicy < ApplicationPolicy
  def index?   = hr_or_above?
  def show?    = hr_or_above?
  def create?  = hr_or_above?
  def new?     = create?
  def open?    = hr_or_above? && record.draft?
  def close?   = hr_or_above? && record.open?
  # Self-assessments on a cycle that's already open (never touches the reviews).
  def open_self_assessments? = hr_or_above? && record.open?
  def export?  = hr_or_above?
  def manage_hiring_needs? = hr_or_above?
end
