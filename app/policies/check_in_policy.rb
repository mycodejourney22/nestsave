# Monthly check-in access rules:
#   super_admin      - everything, read-only for pairs they aren't in
#   hr_admin         - everyone's status, never what was said (except their own)
#   a pair's manager - their own check-ins, notes and private note
#   a pair's report  - their own check-ins and shared notes, never the private note
# Being a manager here depends on the pair, not the role: HR can make anyone
# someone's manager. "View as" previews are view-only, and an employee preview
# hides the manager side.
class CheckInPolicy < ApplicationPolicy
  # Check-ins whose shared notes this person may read.
  def self.visible_to(membership)
    return CheckIn.none unless membership
    base = CheckIn.kept.where(company_id: membership.company_id)
    return base if membership.super_admin?
    as_report = base.where(report_membership_id: membership.id)
    manager_side?(membership) ? as_report.or(managed_by(membership)) : as_report
  end

  # Check-ins whose status this person may see: adds everyone's, for HR.
  def self.status_visible_to(membership)
    return visible_to(membership) unless membership&.hr_or_above?
    CheckIn.kept.where(company_id: membership.company_id)
  end

  # The ones they hold as the manager.
  def self.managed_by(membership)
    return CheckIn.none unless membership && manager_side?(membership)
    CheckIn.kept.where(company_id: membership.company_id, manager_membership_id: membership.id)
  end

  def self.manager_side?(membership)
    !(membership.readonly? && membership.employee?)
  end

  def index?   = employee_or_above?
  def team?    = employee_or_above? && self.class.manager_side?(current_membership)
  def tracker? = hr_or_above? || false
  def settings? = (super_admin? || false) && !preview?

  def show?  = in_company? && (hr_or_above? || manager? || report?)
  def notes? = in_company? && (super_admin? || manager? || report?)

  # Never the report, even when the report is a super admin.
  def private_note? = in_company? && !own_report? && (super_admin? || manager?)

  def log?     = can_act? && manager? && record.loggable?
  def update?  = can_act? && manager? && record.editable?
  def edit?    = log? || update?
  def confirm? = can_act? && report? && record.logged?
  def dispute? = confirm?

  # HR can't cancel a check-in they're part of: a super admin does that.
  def cancel?
    can_act? && record.due? && hr_or_above? && (super_admin? || !(manager? || report?))
  end

  # record is the company.
  def request_one? = employee_or_above? && !preview? && record.check_ins_enabled?

  private

  def in_company?
    current_membership.present? && record.company_id == current_membership.company_id && !record.deleted?
  end

  def can_act?    = in_company? && !preview? && record.company.check_ins_enabled?
  def own_report? = record.report_membership_id == current_membership.id
  alias report? own_report?
  def manager?    = record.manager_membership_id == current_membership.id && self.class.manager_side?(current_membership)
  def preview?    = current_membership&.readonly? || false
end
