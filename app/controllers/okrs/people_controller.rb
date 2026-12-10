module Okrs
  # Super admin only: every HR admin's and manager's OKRs, read-only.
  class PeopleController < BaseController
    before_action :set_period
    before_action :authorize_people

    def index
      objectives = period_individual_objectives.includes(:key_results).to_a
      by_owner   = objectives.group_by(&:owner_membership_id)
      current    = @current_company.company_memberships.active.where(role: Objective::INDIVIDUAL_ROLES)
      # People who left or were demoted still appear if they have OKRs this period.
      memberships = CompanyMembership.where(id: current.select(:id)).or(CompanyMembership.where(id: by_owner.keys))
                                     .includes(:user, :team).to_a
                                     .sort_by { |m| [Objective::INDIVIDUAL_ROLES.include?(m.role) && m.active? ? 0 : 1, m.display_name.downcase] }
      @people = memberships.map do |m|
        objs   = (by_owner[m.id] || []).reject(&:cancelled?)
        counted = objs.reject(&:draft?)
        { membership: m, objectives: objs, count: objs.size,
          progress: counted.any? ? (counted.sum(&:progress) / counted.size).round : nil,
          at_risk: counted.flat_map(&:key_results).count { |kr| !kr.on_track? } }
      end
    end

    def show
      # Includes people who have left: their OKRs stay visible to the super admin.
      @person = @current_company.company_memberships.includes(:user, :team).find(params[:membership_id])
      @objectives = period_individual_objectives.where(owner_membership_id: @person.id)
                                                .includes(:key_results, :parent_objective).ordered.to_a
      raise ActiveRecord::RecordNotFound if @objectives.empty? && !Objective::INDIVIDUAL_ROLES.include?(@person.role)
    end

    private

    def authorize_people
      authorize Objective.new(company: @current_company), :people?
    end

    def period_individual_objectives
      return Objective.none unless @period
      visible_objectives.individual.where(okr_period_id: @period.id)
    end
  end
end
