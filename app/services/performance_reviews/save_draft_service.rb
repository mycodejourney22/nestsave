module PerformanceReviews
  # Saves a partial review. `params` may contain :scores (criterion => 1..5)
  # and any of the text fields / recommendation.
  class SaveDraftService
    FIELDS = %w[strengths weaknesses recommendation training_needed justification].freeze

    def self.call(review:, user:, params:)
      new(review, user, params).call
    end

    def initialize(review, user, params)
      @review = review
      @user   = user
      @params = (params.respond_to?(:to_unsafe_h) ? params.to_unsafe_h : params.to_h).with_indifferent_access
    end

    def call
      return Result.failure("This review can no longer be edited") unless @review.editable?

      ActiveRecord::Base.transaction do
        save_scores
        attrs = @params.slice(*FIELDS)
        attrs["recommendation"] = nil if attrs.key?("recommendation") && attrs["recommendation"].blank?
        if attrs["recommendation"].present? && !PerformanceReview::RECOMMENDATIONS.key?(attrs["recommendation"])
          raise ArgumentError, "Unknown recommendation"
        end
        @review.assign_attributes(attrs)
        @review.status      = "draft"
        @review.reviewer_id = @user.id
        @review.recalculate_overall_score!
        @review.save!
      end
      Result.success(@review)
    rescue => e
      Result.failure(e.message)
    end

    private

    def save_scores
      given = (@params[:scores] || {}).to_h.stringify_keys
      PerformanceReview::CRITERION_KEYS.each do |key|
        next unless given.key?(key)
        value = given[key].to_s.strip
        existing = @review.scores.find_by(criterion: key)
        if value.blank?
          existing&.destroy!
        else
          score = Integer(value)
          raise ArgumentError, "Scores must be between 1 and 5" unless score.between?(1, 5)
          (existing || @review.scores.build(criterion: key)).update!(score: score)
        end
      end
    end
  end
end
