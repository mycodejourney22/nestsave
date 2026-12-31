module RecruitmentHelper
  INPUT_CLASS  = "block w-full rounded-lg border border-gray-300 px-3 py-2.5 text-sm placeholder-gray-400 focus:border-primary-500 focus:outline-none focus:ring-1 focus:ring-primary-500 transition bg-white".freeze
  LABEL_CLASS  = "block text-sm font-medium text-gray-700 mb-1.5".freeze
  CARD_CLASS   = "bg-white rounded-2xl border border-gray-200 shadow-sm".freeze
  PRIMARY_BTN  = "inline-flex items-center justify-center bg-primary-500 hover:bg-primary-600 text-white font-semibold px-4 py-2.5 rounded-xl text-sm transition-colors cursor-pointer".freeze
  OUTLINE_BTN  = "inline-flex items-center justify-center border border-gray-300 bg-white hover:bg-gray-50 text-gray-700 font-medium px-4 py-2.5 rounded-xl text-sm transition-colors cursor-pointer".freeze

  def stage_badge(stage, label: nil, extra: "")
    info = JobApplication::STAGES[stage.to_s]
    return "" unless info
    content_tag(:span, label || info[:label],
                class: "inline-flex items-center rounded-full px-2.5 py-0.5 text-xs font-semibold #{info[:badge]} #{extra}")
  end

  def stage_dot(stage)
    JobApplication::STAGES.dig(stage.to_s, :dot) || "bg-gray-400"
  end

  def opening_status_badge(opening)
    css = opening.open? ? "bg-primary-50 text-primary-700" : "bg-gray-100 text-gray-600"
    content_tag(:span, opening.status_label,
                class: "inline-flex items-center rounded-full px-2.5 py-0.5 text-xs font-semibold #{css}")
  end

  def closing_passed_badge
    content_tag(:span, "Closing date passed",
                class: "inline-flex items-center rounded-full px-2 py-0.5 text-xs font-semibold bg-amber-100 text-amber-800")
  end

  def recommendation_badge(interview)
    return "" if interview.recommendation.blank?
    content_tag(:span, interview.recommendation_label,
                class: "inline-flex items-center rounded-full px-2.5 py-0.5 text-xs font-semibold #{interview.recommendation_badge}")
  end

  def initials_avatar(name_or_initials, size: :sm)
    initials = name_or_initials.to_s.include?(" ") ? name_or_initials.split.first(2).map { |w| w[0] }.join.upcase : name_or_initials
    css = size == :lg ? "w-14 h-14 rounded-2xl text-lg" : "w-9 h-9 rounded-xl text-xs"
    content_tag(:div, initials, class: "#{css} bg-primary-100 text-primary-700 font-bold flex items-center justify-center flex-shrink-0")
  end

  def stage_options(except: nil)
    JobApplication::STAGES.reject { |k, _| k == except }.map { |k, v| [v[:label], k] }
  end

  # Plain-text job description → safe HTML. Lines starting with "- " become a
  # list, blank lines split paragraphs, the rest goes through simple_format.
  # Everything is HTML-escaped first.
  def format_job_text(text, paragraph_class: "text-sm text-gray-700 leading-relaxed mb-3",
                      list_class: "list-disc pl-5 space-y-1 text-sm text-gray-700 mb-3")
    return "".html_safe if text.blank?

    blocks = text.to_s.gsub(/\r\n?/, "\n").split(/\n[ \t]*\n+/)
    parts = blocks.flat_map do |block|
      groups = block.split("\n").chunk_while { |a, b| bullet?(a) == bullet?(b) }
      groups.map do |lines|
        if bullet?(lines.first)
          content_tag(:ul, safe_join(lines.map { |l| content_tag(:li, l.sub(/\A\s*-\s+/, "")) }), class: list_class)
        else
          simple_format(ERB::Util.html_escape(lines.join("\n").strip), { class: paragraph_class }, sanitize: false)
        end
      end
    end
    safe_join(parts)
  end

  def careers_url_for(company)
    careers_url(company.slug)
  end

  def recruitment_new_count
    return 0 unless @current_company && @current_membership&.hr_or_above?
    @recruitment_new_count ||= JobApplication.kept.where(company_id: @current_company.id, stage: "new").count
  end

  def manager_upcoming_interviews_count
    return 0 unless @current_company && @current_membership&.team_manager?
    @manager_upcoming_interviews_count ||=
      Interview.upcoming.where(interviewer_id: current_user.id,
                               job_application_id: JobApplicationPolicy.visible_to(@current_membership).select(:id)).count
  end

  def history_entry_text(change, application)
    if change.initial?
      if application.from_careers_page?
        safe_join(["Applied through the careers page"])
      else
        by = change.changer&.full_name || application.adder&.full_name || "HR"
        "Added by #{by} (#{application.source_label})"
      end
    else
      safe_join(["Moved to ", content_tag(:strong, JobApplication.stage_label(change.to_stage)),
                 (" by #{change.changer.full_name}" if change.changer)].compact)
    end
  end

  def interviewer_label(user, company)
    return "Not set" unless user
    title = CompanyMembership.kept.find_by(company_id: company.id, user_id: user.id)&.employee_profile&.job_title
    title.present? ? "#{user.full_name} (#{title})" : user.full_name
  end

  def in_company_zone(time, company)
    time&.in_time_zone(company.timezone)
  end

  # "29 Dec, 14:05" ("29 Dec 2026, 14:05" with year: true) in the company's zone; the local-time controller then shows
  # it in the viewer's own zone (sign-up sets every company's zone to London).
  def local_time_tag(time, company, year: false)
    time_tag time, in_company_zone(time, company).strftime(year ? "%-d %b %Y, %H:%M" : "%-d %b, %H:%M"),
             datetime: time.utc.iso8601, data: { controller: "local-time", local_time_year_value: year }
  end

  private

  def bullet?(line)
    line.match?(/\A\s*-\s+/)
  end
end
