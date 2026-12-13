module SelfAssessments
  # Saves the employee's personal answers and self-scores as a draft.
  # `params` may contain any SelfAssessment::PERSONAL_FIELDS and
  # :scores => { criterion => { score:, comment: } }.
  #
  # Never touches company feedback: that's only ever sent by SubmitService.
  class SaveDraftService
    def self.call(self_assessment:, user:, params:)
      new(self_assessment, user, params).call
    end

    def initialize(self_assessment, user, params)
      @sa     = self_assessment
      @user   = user
      @params = (params.respond_to?(:to_unsafe_h) ? params.to_unsafe_h : params.to_h).with_indifferent_access
    end

    def call
      return Result.failure("This self-assessment can no longer be edited") unless @sa.editable?
      return Result.failure("You can only edit your own self-assessment") unless own?

      ActiveRecord::Base.transaction do
        save_scores
        attrs = @params.slice(*SelfAssessment::PERSONAL_FIELDS).transform_values { |v| v.to_s.strip.presence }
        @sa.assign_attributes(attrs)
        @sa.status = "draft"
        @sa.recalculate_overall_self_score!
        @sa.save!
      end
      Result.success(@sa)
    rescue ActiveRecord::RecordInvalid => e
      Result.failure(e.record.errors.full_messages.to_sentence)
    rescue ArgumentError => e
      Result.failure(e.message)
    end

    private

    def own?
      @sa.employee_profile.company_membership.user_id == @user.id
    end

    def save_scores
      given = (@params[:scores] || {}).to_h.stringify_keys
      PerformanceReview::CRITERION_KEYS.each do |key|
        next unless given.key?(key)
        entry   = given[key].is_a?(Hash) ? given[key].with_indifferent_access : { score: given[key] }
        value   = entry[:score].to_s.strip
        comment = entry.key?(:comment) ? entry[:comment].to_s.strip.presence : :keep
        existing = @sa.scores.find_by(criterion: key)

        if value.blank?
          existing&.destroy!
          next
        end
        score = Integer(value, exception: false)
        raise ArgumentError, "Self-scores must be between 1 and 5" unless score&.between?(1, 5)
        record = existing || @sa.scores.build(criterion: key)
        record.score   = score
        record.comment = comment unless comment == :keep
        record.save!
      end
    end
  end
end
