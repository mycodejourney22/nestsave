module OrgChartHelper
  ORG_AVATAR_COLORS = {
    owner:   "bg-primary-900 text-white",
    manager: "bg-primary-100 text-primary-800",
    person:  "bg-gray-100 text-gray-700"
  }.freeze

  ORG_ROW_INDENTS = %w[pl-3 pl-8 pl-12 pl-16].freeze

  def org_avatar(person, kind = :person, size: "w-9 h-9 text-xs")
    tag.span(person.initials, "aria-hidden": true,
             class: "#{size} #{ORG_AVATAR_COLORS.fetch(kind)} rounded-full flex items-center justify-center flex-shrink-0 font-semibold")
  end

  # The owner's line says "Owner" when they have no job title.
  def org_job_title(person, chart)
    person.job_title || ("Owner" if person.equal?(chart.owner))
  end

  def org_avatar_kind(person, chart)
    return :owner if person.equal?(chart.owner)
    person.reports.any? ? :manager : :person
  end

  def org_you_badge
    tag.span("You", class: "inline-flex items-center rounded-full bg-primary-600 px-2 py-0.5 text-xs font-semibold text-white")
  end

  def org_row_indent(depth) = ORG_ROW_INDENTS[depth] || ORG_ROW_INDENTS.last

  # Sidebar (HR): teams without a manager plus reporting lines being ignored.
  def reporting_lines_to_check_count
    return 0 unless @current_membership&.hr_or_above?
    OrgChart::Review.new(@current_company).count
  end

  def reporting_line_source(entry)
    case entry.line.source
    when :top  then "Owner"
    when :team then "From team: #{entry.team.name}"
    when :hr   then "Set by HR"
    when :owner then "Default: owner"
    else "No owner"
    end
  end
end
