module Okrs
  # Creates or updates an objective with its key results (add, edit, remove).
  # The level comes from the owner's role: super admin -> company,
  # HR admin / team manager -> individual.
  #
  # params: title, description, okr_period_id, parent_objective_id,
  #         key_results: [{ id, title, metric_type, start_value, target_value, unit, _destroy }]
  # Key result rows left completely blank are ignored (the form always offers spare rows).
  class SaveObjectiveService
    KR_FIELDS = %w[title metric_type start_value target_value unit].freeze

    def self.call(objective:, membership:, user:, params:)
      new(objective, membership, user, params).call
    end

    def initialize(objective, membership, user, params)
      @objective  = objective
      @membership = membership
      @user       = user
      @params     = (params.respond_to?(:to_unsafe_h) ? params.to_unsafe_h : params.to_h).with_indifferent_access
    end

    def call
      if @objective.new_record?
        @objective.company          = @membership.company
        @objective.owner_membership = @membership
        @objective.level            = @membership.super_admin? ? "company" : "individual"
        @objective.status           = "draft"
        @objective.created_by       = @user.id
      end
      return Result.failure("This objective can no longer be edited") if @objective.persisted? && @objective.read_only?

      ActiveRecord::Base.transaction do
        assign_objective
        @objective.save!
        save_key_results
        if @objective.active? && @objective.key_results.reload.empty?
          raise ArgumentError, "An active objective needs at least one key result"
        end
        @objective.recalculate_progress!
      end
      Result.success(@objective)
    rescue ActiveRecord::RecordInvalid => e
      Result.failure(e.record.errors.full_messages.to_sentence)
    rescue => e
      Result.failure(e.message)
    end

    private

    def assign_objective
      @objective.assign_attributes(@params.slice(:title, :description).transform_values { |v| v.to_s.strip })

      if @params.key?(:okr_period_id)
        period = OkrPeriod.kept.where(company_id: @objective.company_id).find_by(id: @params[:okr_period_id])
        raise ArgumentError, "Choose a period" unless period
        raise ArgumentError, "#{period.name} is closed" if period.closed? && period.id != @objective.okr_period_id_was
        @objective.okr_period = period
      end

      if @objective.individual?
        parent_id = @params.key?(:parent_objective_id) ? @params[:parent_objective_id].presence : @objective.parent_objective_id
        # Changing the period clears the link: company objectives belong to one period.
        parent_id = nil if @objective.will_save_change_to_okr_period_id? && @objective.persisted?
        @objective.parent_objective_id = parent_id
      else
        @objective.parent_objective_id = nil
      end
    end

    def save_key_results
      rows = Array(@params[:key_results].is_a?(Hash) ? @params[:key_results].values : @params[:key_results])
      existing = @objective.key_results.reload.index_by(&:id)
      position = 0

      rows.each do |row|
        row = row.to_h.with_indifferent_access
        kr  = row[:id].present? ? existing[row[:id]] : nil
        raise ArgumentError, "Unknown key result" if row[:id].present? && kr.nil?

        if ActiveModel::Type::Boolean.new.cast(row[:_destroy])
          kr&.soft_delete!
          next
        end
        next if kr.nil? && KR_FIELDS.all? { |f| row[f].blank? || f == "metric_type" }

        kr ||= @objective.key_results.build(company_id: @objective.company_id)
        attrs = row.slice(*KR_FIELDS).to_h
        attrs["metric_type"] = attrs["metric_type"].presence || kr.metric_type || "number"
        unless KeyResult::METRIC_TYPES.key?(attrs["metric_type"])
          raise ArgumentError, "Unknown metric type"
        end
        %w[start_value target_value].each { |f| attrs[f] = parse_number(attrs[f]) if attrs.key?(f) }
        if attrs["metric_type"] == "milestone"
          attrs.merge!("start_value" => nil, "target_value" => nil, "unit" => nil)
          kr.current_value = nil
        end
        kr.assign_attributes(attrs.merge("position" => position))
        position += 1
        kr.save!
      end

      count = @objective.key_results.reload.size
      if count > Objective::MAX_KEY_RESULTS
        raise ArgumentError, "An objective can have at most #{Objective::MAX_KEY_RESULTS} key results"
      end
    end

    def parse_number(value)
      return nil if value.blank?
      BigDecimal(value.to_s.delete(",").strip)
    rescue ArgumentError
      raise ArgumentError, "Values must be numbers"
    end
  end
end
