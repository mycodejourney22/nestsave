# The organogram: every member of the company. What it shows about people is
# limited by OrgChart::Person. The record is the company.
class OrgChartPolicy < ApplicationPolicy
  def show? = employee_or_above?
end
