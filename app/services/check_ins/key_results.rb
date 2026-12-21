module CheckIns
  # The report's key results that can be linked to a check-in. OKRs are only
  # visible to their owner and super admins, so managers who aren't super
  # admins aren't offered any.
  module KeyResults
    module_function

    # Active ones, plus any already linked to this check-in.
    def options_for(check_in)
      scope = owned_by_report(check_in, check_in.manager_membership)
      scope.where(objectives: { status: "active" }).or(scope.where(id: check_in.key_result_ids_was || []))
           .order("objectives.title", :position).to_a
    end

    # The linked ones this viewer may see.
    def linked_to(check_in, viewer)
      return [] if check_in.key_result_ids.empty?
      owned_by_report(check_in, viewer).where(id: check_in.key_result_ids).order(:position).to_a
    end

    def owned_by_report(check_in, viewer)
      objectives = ObjectivePolicy.visible_to(viewer).individual.where(owner_membership_id: check_in.report_membership_id)
      KeyResult.kept.joins(:objective).includes(:objective).where(objective_id: objectives.select(:id))
    end
  end
end
