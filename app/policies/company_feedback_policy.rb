# Anonymous company feedback results for a review cycle. HR only, and only ever
# as totals (see SelfAssessments::CompanyFeedbackResults). The record is the
# ReviewCycle.
class CompanyFeedbackPolicy < ApplicationPolicy
  def show?   = hr_or_above?
  def export? = hr_or_above?
end
