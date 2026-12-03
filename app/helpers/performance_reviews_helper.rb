module PerformanceReviewsHelper
  def recommendation_pill(recommendation, count: nil, size: :sm)
    meta = PerformanceReview::RECOMMENDATIONS[recommendation.to_s]
    return content_tag(:span, "—", class: "text-gray-400") unless meta
    label = count ? "#{meta[:label]} · #{count}" : meta[:label]
    pad = size == :md ? "px-3 py-1 text-sm" : "px-2.5 py-0.5 text-xs"
    content_tag(:span, label, class: "inline-flex items-center rounded-full font-medium #{pad} #{meta[:badge]}")
  end

  def review_status_pill(review)
    content_tag(:span, review.status_label,
                class: "inline-flex items-center rounded-full px-2.5 py-0.5 text-xs font-medium #{review.status_badge}")
  end

  def review_score(value, precision: 1)
    value.nil? ? "—" : number_with_precision(value, precision: precision)
  end

  # Sidebar badge for team managers: their team's incomplete reviews in open cycles.
  def manager_reviews_to_complete_count(membership)
    return 0 unless membership&.team_manager?
    PerformanceReviewPolicy.visible_to(membership)
      .pending.joins(:review_cycle)
      .where(review_cycles: { status: "open", deleted_at: nil })
      .count
  end

  def initials_for(name)
    name.to_s.split.first(2).map { |w| w[0]&.upcase }.join.presence || "?"
  end

  # Name shown in the Reviewer column: whoever saved it, else who is expected to.
  def expected_reviewer_name(review, managers_by_team)
    return review.reviewer.full_name if review.reviewer
    return "HR" if review.reviewer_role == :hr
    managers_by_team[review.employee_profile.team_id]&.user&.full_name || "—"
  end
end
