module OkrsHelper
  def okr_status_badge(objective)
    content_tag(:span, objective.status_label,
                class: "inline-flex items-center rounded-full px-2 py-0.5 text-[11px] font-medium #{objective.status_badge}")
  end

  # Plain Tailwind progress bar. `color` is a bg-* class.
  def okr_progress_bar(percent, color: "bg-primary-500", height: "h-1.5", track: "bg-gray-100")
    pct = percent.to_f.clamp(0, 100)
    content_tag(:div, class: "#{height} rounded-full #{track} overflow-hidden", role: "progressbar",
                      "aria-valuenow": pct.round, "aria-valuemin": 0, "aria-valuemax": 100) do
      content_tag(:div, "", class: "h-full rounded-full #{color}", style: "width: #{pct}%")
    end
  end

  def okr_confidence(key_result, size: :sm)
    meta = key_result.confidence_meta
    content_tag(:span, class: "inline-flex items-center gap-1.5 #{size == :sm ? 'text-xs' : 'text-sm'} text-gray-700") do
      content_tag(:span, "", class: "w-2 h-2 rounded-full #{meta[:dot]}") + meta[:label]
    end
  end

  def okr_percent(value)
    "#{value.to_f.round}%"
  end

  def okr_bar_color(key_result)
    key_result.confidence_meta[:bar]
  end

  # "2 HR admins, 7 managers"
  def okr_people_breakdown(hr, managers)
    [("#{hr} #{'HR admin'.pluralize(hr)}" if hr.positive?), ("#{managers} #{'manager'.pluralize(managers)}" if managers.positive?)]
      .compact.join(", ").presence || "No HR admins or managers yet"
  end

  def okr_days_ago(time)
    return nil unless time
    days = (Date.current - time.to_date).to_i
    days.zero? ? "today" : "#{days} #{'day'.pluralize(days)} ago"
  end
end
