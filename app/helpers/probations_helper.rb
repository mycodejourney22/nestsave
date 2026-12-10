module ProbationsHelper
  PILL = "inline-flex items-center rounded-full px-2.5 py-0.5 text-xs font-medium".freeze

  def probation_status_pill(probation)
    content_tag(:span, probation.status_label, class: "#{PILL} #{probation.status_badge} #{'line-through' if probation.cancelled?}")
  end

  def probation_progress_pill(review)
    return "".html_safe unless review.progress
    content_tag(:span, review.progress_label, class: "#{PILL} #{review.progress_badge}")
  end

  def probation_recommendation_pill(review)
    return "".html_safe unless review.final? && review.recommendation
    content_tag(:span, review.recommendation_label, class: "#{PILL} #{review.recommendation_badge}")
  end

  def probation_date(date, year: false)
    return "—" unless date
    date.strftime(year ? "%-d %b %Y" : "%-d %b")
  end

  # Reviewer column: the active team manager, else "HR reviews". Same rule as
  # Probations::Notifier.team_manager_for, using a preloaded map.
  def probation_reviewer_name(probation, managers_by_team)
    profile    = probation.employee_profile
    membership = profile.company_membership
    return "HR reviews" if Probations::Notifier::HR_REVIEWED_ROLES.include?(membership.role) || profile.team_id.nil?
    manager = managers_by_team[profile.team_id]
    return "HR reviews" if manager.nil? || manager.user_id == membership.user_id
    manager.display_name
  end

  def probation_hr_reviews?(probation, managers_by_team)
    probation_reviewer_name(probation, managers_by_team) == "HR reviews"
  end

  # One chip per review: green submitted (outlined while HR hasn't read it),
  # blue open now, red overdue, grey upcoming or skipped.
  def probation_review_chip(review, today: Date.current, link: nil)
    classes, state =
      if review.submitted?
        [review.unread_by_hr? ? "bg-primary-50 text-primary-700 ring-2 ring-inset ring-primary-500" : "bg-primary-50 text-primary-700",
         review.unread_by_hr? ? "submitted #{probation_date(review.submitted_at&.to_date)}, not read by HR yet" : "submitted #{probation_date(review.submitted_at&.to_date)}"]
      elsif review.skipped?
        ["bg-gray-50 text-gray-400 line-through", "skipped"]
      elsif review.overdue?(today)
        ["bg-red-50 text-red-700", "overdue #{review.days_overdue(today)} #{'day'.pluralize(review.days_overdue(today))}"]
      elsif review.window_open?(today)
        ["bg-blue-50 text-blue-700", review.draft? ? "draft started, due #{probation_date(review.due_on)}" : "open now, due #{probation_date(review.due_on)}"]
      else
        ["bg-gray-100 text-gray-500", "upcoming, due #{probation_date(review.due_on)}"]
      end
    tip = "#{review.title}: #{state}"
    chip = content_tag(:span, review.short_label, title: tip, "aria-label": tip,
                       class: "inline-flex items-center rounded-md px-1.5 py-0.5 text-[11px] font-semibold #{classes}")
    link ? link_to(chip, link) : chip
  end

  # What the Status column says, most urgent first.
  # Returns { label:, badge:, note:, action:, review: }.
  def probation_status_summary(probation, today: Date.current)
    red, blue, amber, grey = "bg-red-50 text-red-700", "bg-blue-50 text-blue-700", "bg-amber-50 text-amber-700", "bg-gray-100 text-gray-700"
    unless probation.open?
      unread = probation.unread_reviews.first
      return { label: "New report", badge: blue, note: "#{unread.short_label} not read yet", review: unread } if unread
      return { label: probation.status_label, badge: probation.status_badge }
    end

    final = probation.final_review
    recommendation = final&.submitted? && final.recommendation ? "Manager #{final.recommendation_label.sub('Recommends', 'recommends')}" : nil

    if probation.decision_overdue?(today)
      return { label: "Decision overdue", badge: red, note: recommendation }
    end
    if (overdue = probation.overdue_reviews(today).min_by(&:due_on))
      days = overdue.days_overdue(today)
      return { label: "#{overdue.short_label} overdue #{days} #{'day'.pluralize(days)}", badge: red, action: :overdue, review: overdue }
    end
    if (unread = probation.unread_reviews.max_by(&:month_number))
      return { label: "New report", badge: blue, note: "#{unread.short_label}: #{unread.progress_label&.downcase}", review: unread }
    end
    if probation.decision_due?(today)
      return { label: "Decision due #{probation_date(probation.ends_on)}", badge: amber, note: recommendation }
    end
    next_review = probation.next_unfinished_review
    if next_review&.window_open?(today)
      return { label: "#{next_review.short_label} due #{probation_date(next_review.due_on)}", badge: grey, review: next_review }
    end
    { label: "On schedule", badge: grey }
  end

  def probation_rating_class(value)
    value && value <= 2 ? "text-red-600 font-semibold" : "text-gray-900"
  end

  # Sidebar (HR): probations needing action.
  def probations_needing_action_count(membership)
    return 0 unless membership&.hr_or_above?
    ProbationPolicy.visible_to(membership)
      .where(id: ProbationReview.unread.select(:probation_id))
      .or(ProbationPolicy.visible_to(membership).open.where(id: overdue_probation_ids(membership.company_id)))
      .or(ProbationPolicy.visible_to(membership).open.where("probations.ends_on <= ?", Date.current + Probation::DECISION_WARNING_DAYS))
      .count
  end

  # Sidebar (managers): their team's reviews that are open now or overdue.
  def manager_probation_reviews_due_count(membership)
    return 0 unless membership&.team_manager?
    ProbationReviewPolicy.visible_to(membership)
      .joins(:probation).merge(Probation.open)
      .where(status: ProbationReview::UNFINISHED)
      .where("probation_reviews.due_on <= ?", Date.current + ProbationReview::WINDOW_DAYS)
      .count
  end

  private

  def overdue_probation_ids(company_id)
    ProbationReview.unfinished.where(company_id: company_id)
                   .where("probation_reviews.due_on < ?", Date.current).select(:probation_id)
  end
end
