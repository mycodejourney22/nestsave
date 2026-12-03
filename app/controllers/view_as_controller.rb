# "View as": lets a real super admin preview the app as another role.
# The preview is held in the session only; no role is ever written to the
# database. See ViewAs::EffectiveMembership.
class ViewAsController < ApplicationController
  before_action :require_real_super_admin!

  def create
    role = params[:role].to_s

    unless ViewAs::EffectiveMembership::ROLES.include?(role)
      session.delete(ViewAs::EffectiveMembership::SESSION_KEY)
      return redirect_back fallback_location: admin_dashboard_path(@current_company.slug),
                           alert: "That role can't be previewed."
    end

    if role == "team_manager" && ViewAs::EffectiveMembership.preview_team(@current_company).nil?
      return redirect_back fallback_location: admin_dashboard_path(@current_company.slug),
                           alert: "Create a team first to preview the manager view."
    end

    if role == "employee" && @real_membership.employee_profile.nil?
      return redirect_back fallback_location: admin_dashboard_path(@current_company.slug),
                           alert: "You don't have an employee profile in this company yet."
    end

    session[ViewAs::EffectiveMembership::SESSION_KEY] = {
      "company_id" => @current_company.id,
      "user_id"    => current_user.id,
      "role"       => role
    }
    log_switch(role)
    redirect_to home_for(role), notice: "Now viewing as #{helpers.view_as_role_label(role)}."
  end

  def destroy
    session.delete(ViewAs::EffectiveMembership::SESSION_KEY)
    log_switch("super_admin")
    redirect_to admin_dashboard_path(@current_company.slug), notice: "Back to super admin view."
  end

  private

  # Always the real membership: a super admin previewing as an employee must
  # still be able to switch back.
  def require_real_super_admin!
    return if @real_membership&.super_admin?
    redirect_to root_path, alert: "Access denied."
  end

  def home_for(role)
    slug = @current_company.slug
    case role
    when "hr_admin"     then admin_dashboard_path(slug)
    when "team_manager" then manager_performance_reviews_path(slug)
    when "employee"     then employee_dashboard_path(slug)
    end
  end

  def log_switch(role)
    Rails.logger.info("[view_as] user=#{current_user.id} company=#{@current_company.id} role=#{role}")
  end
end
