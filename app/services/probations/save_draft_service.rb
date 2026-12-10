module Probations
  # Saves a partial probation review. `params` may contain :ratings
  # (criterion => 1..5) and any of the text / choice fields.
  class SaveDraftService
    TEXT_FIELDS  = %w[going_well concerns support_actions justification].freeze
    FINAL_FIELDS = %w[recommendation recommended_extension_months justification].freeze

    def self.call(review:, user:, params:, today: Date.current)
      new(review, user, params, today).call
    end

    def initialize(review, user, params, today)
      @review = review
      @user   = user
      @params = (params.respond_to?(:to_unsafe_h) ? params.to_unsafe_h : params.to_h).with_indifferent_access
      @today  = today
    end

    def call
      unless @review.editable?(@today)
        return Result.failure(@review.window_open?(@today) ? "This review can no longer be edited" :
                                "This review opens on #{@review.window_opens_on.strftime('%-d %b %Y')}")
      end

      ActiveRecord::Base.transaction do
        assign_ratings
        assign_choice(:progress, ProbationReview::PROGRESS)
        @review.assign_attributes(@params.slice(*(TEXT_FIELDS - (@review.final? ? [] : ["justification"]))))
        assign_recommendation if @review.final?
        @review.status      = "draft"
        @review.reviewer_id = @user.id
        @review.save!
      end
      Result.success(@review)
    rescue => e
      Result.failure(e.message)
    end

    private

    def assign_ratings
      given = (@params[:ratings] || {}).to_h.stringify_keys
      ProbationReview::CRITERION_KEYS.each do |key|
        next unless given.key?(key)
        value = given[key].to_s.strip
        if value.blank?
          @review["rating_#{key}"] = nil
        else
          rating = Integer(value, exception: false)
          raise ArgumentError, "Ratings must be between 1 and 5" unless rating&.between?(1, 5)
          @review["rating_#{key}"] = rating
        end
      end
    end

    def assign_choice(field, allowed)
      return unless @params.key?(field)
      value = @params[field].presence
      raise ArgumentError, "Unknown #{field.to_s.humanize.downcase}" if value && !allowed.key?(value)
      @review[field] = value
    end

    def assign_recommendation
      assign_choice(:recommendation, ProbationReview::RECOMMENDATIONS)
      if @review.recommend_extend?
        if @params.key?(:recommended_extension_months)
          months = @params[:recommended_extension_months].presence
          @review.recommended_extension_months = months && Integer(months, exception: false)
        end
      else
        @review.recommended_extension_months = nil
      end
    end
  end
end
