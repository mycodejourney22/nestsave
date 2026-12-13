module SelfAssessmentsHelper
  SA_INPUT = "w-full rounded-xl border border-gray-200 px-3.5 py-2.5 text-sm focus:border-primary-500 focus:ring-primary-500 disabled:bg-gray-50".freeze

  def self_assessment_status_pill(sa)
    return content_tag(:span, "—", class: "text-sm text-gray-400") unless sa
    content_tag(:span, sa.status_label,
                class: "inline-flex items-center rounded-full px-2.5 py-0.5 text-xs font-medium #{sa.status_badge}")
  end

  # Read-only display of one personal answer.
  def self_assessment_answer(sa, field)
    value = sa[field]
    return content_tag(:span, "No answer", class: "text-gray-400") if value.blank?
    case SelfAssessment::Questions::PERSONAL.dig(field, :type)
    when :rating    then "#{value} / 5"
    when :choice    then SelfAssessment::Questions.choice_label(field, value)
    when :colleague then sa.shout_out_employee&.full_name || "A colleague"
    else simple_format(value, class: "whitespace-pre-line")
    end
  end

  # Radio buttons styled like the review form's score buttons. Works without JS.
  def sa_option_buttons(name:, options:, selected:, disabled: false, data: {}, size: "w-11 h-11")
    safe_join(options.map do |value, label|
      content_tag(:label, class: "cursor-pointer") do
        tag.input(type: "radio", class: "peer sr-only", name: name, value: value,
                  checked: selected.to_s == value.to_s && selected.to_s.present?, disabled: disabled, data: data) +
          content_tag(:span, label,
                      class: "#{size} px-3 flex items-center justify-center rounded-xl border border-gray-200 text-sm font-medium text-gray-700 " \
                             "hover:border-primary-400 peer-checked:bg-primary-500 peer-checked:border-primary-500 peer-checked:text-white " \
                             "peer-focus-visible:ring-2 peer-focus-visible:ring-primary-300 peer-disabled:cursor-not-allowed transition-colors")
      end
    end)
  end

  # Sidebar dot / dashboard card (employee): their open, unsubmitted self-assessment.
  def self_assessment_due(membership)
    return nil unless membership
    @self_assessment_due ||= SelfAssessmentPolicy.own_for(membership).pending
                               .joins(:review_cycle)
                               .where(review_cycles: { status: "open", deleted_at: nil })
                               .includes(:review_cycle).first
  end

  # Sidebar (managers): submitted self-assessments from their team in open cycles.
  def manager_self_assessments_count(membership)
    return 0 unless membership&.team_manager?
    SelfAssessmentPolicy.visible_to(membership)
      .joins(:review_cycle).where(review_cycles: { status: "open", deleted_at: nil }).count
  end

  # Sidebar (HR): the cycle to open "Company feedback" on.
  def company_feedback_cycle(company)
    ReviewCycle.kept.where(company_id: company.id).where.not(status: "draft").recent_first.first
  end

  def enps_label(value)
    return "—" if value.nil?
    value.positive? ? "+#{value}" : value.to_s
  end
end
