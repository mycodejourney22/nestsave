module Okrs
  # Records a check-in, updates the key result (value or done, confidence,
  # progress) and recalculates the objective's progress.
  class CheckInService
    def self.call(key_result:, user:, membership:, value: nil, completed: nil, confidence:, note: nil)
      new(key_result, user, membership, value, completed, confidence, note).call
    end

    def initialize(key_result, user, membership, value, completed, confidence, note)
      @key_result = key_result
      @user       = user
      @membership = membership
      @value      = value
      @completed  = ActiveModel::Type::Boolean.new.cast(completed) || false
      @confidence = confidence.to_s
      @note       = note.to_s.strip
    end

    def call
      # Fresh copy: the objective may have been completed or its period closed since it was loaded.
      objective = @key_result.objective.reload
      return Result.failure("Check-ins are closed for this objective") if objective.read_only? || !objective.active?
      return Result.failure("You can't check in on this objective") unless ObjectivePolicy.new(@user, objective).check_in?
      return Result.failure("Choose a confidence level") unless KeyResult::CONFIDENCE.key?(@confidence)

      value = nil
      unless @key_result.metric_milestone?
        return Result.failure("Enter the new value") if @value.blank?
        value = BigDecimal(@value.to_s.delete(",").strip)
      end

      check_in = nil
      ActiveRecord::Base.transaction do
        @key_result.lock!
        check_in = @key_result.check_ins.create!(
          company_id: @key_result.company_id, membership: @membership,
          previous_value: @key_result.current_value, value: value,
          completed: @key_result.metric_milestone? ? @completed : nil,
          confidence: @confidence, note: @note.presence
        )
        if @key_result.metric_milestone?
          @key_result.update!(completed: @completed, confidence: @confidence)
        else
          @key_result.update!(current_value: value, confidence: @confidence)
        end
        objective.recalculate_progress!
      end
      Result.success(check_in)
    rescue ArgumentError
      Result.failure("The new value must be a number")
    rescue => e
      Result.failure(e.message)
    end
  end
end
