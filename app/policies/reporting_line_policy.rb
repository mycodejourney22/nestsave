# HR's reporting lines page. The record is the company.
class ReportingLinePolicy < ApplicationPolicy
  def index?     = hr_or_above?
  def update?    = hr_or_above?
  def set_owner? = super_admin?
end
