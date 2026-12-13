module SelfAssessments
  # Company-wide (or per-team) results of the anonymous company feedback, for HR.
  #
  # Anonymity rules:
  #   - nothing is shown for a group with fewer than MIN_GROUP_SIZE responses,
  #     the company total included
  #   - a team can only be picked when it has MIN_GROUP_SIZE+ responses AND the
  #     responses in all the smaller groups add up to 0 or MIN_GROUP_SIZE+.
  #     Otherwise "company total minus the big teams" would reveal a small team.
  #   - comments come back in random order, never in the order they were sent
  class CompanyFeedbackResults
    MIN = CompanyFeedbackResponse::MIN_GROUP_SIZE
    NO_TEAM = "none".freeze

    attr_reader :cycle, :team_id, :search

    def initialize(cycle:, team_id: nil, search: nil)
      @cycle   = cycle
      @team_id = team_id.presence
      @search  = search.to_s.strip.presence
    end

    def all_responses
      CompanyFeedbackResponse.where(review_cycle_id: cycle.id, company_id: cycle.company_id)
    end

    def total_count
      @total_count ||= all_responses.count
    end

    def enough_overall?
      total_count >= MIN
    end

    # Team ids (or NO_TEAM) that may be shown on their own.
    def selectable_team_ids
      @selectable_team_ids ||= begin
        counts = all_responses.group(:team_id).count.transform_keys { |k| k || NO_TEAM }
        big, small = counts.partition { |_, n| n >= MIN }
        small_total = small.sum { |_, n| n }
        if !enough_overall? || big.size < 2 && small_total.zero? || (small_total.positive? && small_total < MIN)
          # One big group and nothing else is just the company total again; a
          # small remainder could be worked out by subtraction.
          []
        else
          big.map(&:first)
        end
      end
    end

    def team_filter_allowed?(id)
      selectable_team_ids.include?(id)
    end

    # Applies the team filter only when it's allowed; nil means "can't show".
    def scope
      return nil unless enough_overall?
      return all_responses unless team_id
      return nil unless team_filter_allowed?(team_id)
      team_id == NO_TEAM ? all_responses.where(team_id: nil) : all_responses.where(team_id: team_id)
    end

    def visible?
      !scope.nil?
    end

    def count
      scope&.count.to_i
    end

    def employee_count
      sas = SelfAssessment.kept.where(review_cycle_id: cycle.id, company_id: cycle.company_id)
      if team_id && visible?
        sas = sas.joins(:employee_profile)
                 .where(employee_profiles: { team_id: team_id == NO_TEAM ? nil : team_id })
      end
      sas.count
    end

    def response_rate
      total = employee_count
      total.zero? ? 0 : (count * 100.0 / total).round
    end

    def enps
      return nil unless visible?
      self.class.enps_for(scope)
    end

    # eNPS = % promoters (9-10) - % detractors (0-6), over answered scores.
    def self.enps_for(relation)
      scores = relation.where.not(recommend_score: nil).pluck(:recommend_score)
      return nil if scores.size < MIN
      promoters  = scores.count { |s| s >= 9 }
      detractors = scores.count { |s| s <= 6 }
      ((promoters - detractors) * 100.0 / scores.size).round
    end

    # Change against the previous closed cycle, company-wide only.
    def enps_delta
      return nil if team_id
      prev = cycle.previous_closed_cycle
      return nil unless prev && (now = enps)
      before = self.class.enps_for(CompanyFeedbackResponse.where(review_cycle_id: prev.id, company_id: cycle.company_id))
      before && { change: now - before, cycle: prev }
    end

    def distribution
      counts = scope.where.not(recommend_score: nil).group(:recommend_score).count
      (0..10).to_h { |n| [n, counts[n].to_i] }
    end

    def choice_counts(field)
      counts = scope.where.not(field => nil).group(field).count
      SelfAssessment::Questions::CHOICES[field].to_h { |k, label| [label, counts[k].to_i] }
    end

    def feels_informed_average
      scope.average(:feels_informed)&.round(1)
    end

    # { field => [comment, ...] } in random order, optionally filtered by search.
    def comments
      CompanyFeedbackResponse::COMMENT_FIELDS.to_h do |field|
        rel = scope.where.not(field => [nil, ""])
        rel = rel.where("#{field} ILIKE ?", "%#{ActiveRecord::Base.sanitize_sql_like(search)}%") if search
        [field, rel.pluck(field).shuffle]
      end
    end

    # CSV of the anonymous rows: company-wide only, no team, random row order.
    def csv_rows
      return [] unless enough_overall?
      all_responses.pluck(*CompanyFeedbackResponse::FIELDS).shuffle
    end
  end
end
