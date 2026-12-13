# Every label on the self-assessment form, kept in one place so questions can
# become configurable per company later.
#
# Personal answers (stored on self_assessments) are listed in PERSONAL.
# Company answers (section 4) are anonymous and stored on
# company_feedback_responses: see COMPANY.
module SelfAssessment::Questions
  CHOICES = {
    "previous_goals_outcome"            => { "achieved" => "Achieved", "partly" => "Partly", "not_achieved" => "Not achieved" },
    "workload"                          => { "too_light" => "Too light", "about_right" => "About right", "too_heavy" => "Too heavy" },
    "feedback_frequency"                => { "too_little" => "Too little", "about_right" => "About right", "too_much" => "Too much" },
    "interested_in_more_responsibility" => { "yes" => "Yes", "maybe" => "Maybe", "no" => "No" },
    "has_tools"                         => { "yes" => "Yes", "partly" => "Partly", "no" => "No" },
    "sees_self_here_next_year"          => { "yes" => "Yes", "not_sure" => "Not sure", "no" => "No" }
  }.freeze

  # type: :text, :rating (1-5), :choice (CHOICES), :nps (0-10), :colleague
  PERSONAL = {
    # 1. Looking back
    "standout_moment"   => { label: "What was your standout moment this year?", type: :text },
    "proudest_work"     => { label: "What piece of work are you most proud of, and why?", type: :text },
    "learned"           => { label: "What did you learn or get better at?", type: :text },
    "biggest_challenge" => { label: "What was your biggest challenge, and how did you handle it?", type: :text },
    "frustrations"      => { label: "What frustrated you most at work, and what would have helped?", type: :text },
    "do_differently"    => { label: "Is there anything you'd do differently?", type: :text },
    "previous_goals_outcome" => { label: "Did you achieve these?", type: :choice },
    "previous_goals_review"  => { label: "What helped or got in the way?", type: :text },
    # 2. Role and wellbeing
    "workload"          => { label: "How manageable is your workload?", type: :choice },
    "role_clarity"      => { label: "How clear are your role and what's expected of you?", type: :rating },
    "feels_recognised"  => { label: "Do you feel your work is recognised and valued?", type: :rating },
    "work_life_balance" => { label: "How would you rate your work-life balance?", type: :rating },
    "outside_work_note" => { label: "Is there anything outside work affecting you that you'd like us to know about?", type: :text, optional_label: true },
    # 3. Manager and team (HR only)
    "manager_support"    => { label: "How well does your manager support you?", type: :rating },
    "feedback_frequency" => { label: "Do you get enough feedback on your work?", type: :choice },
    "manager_one_thing"  => { label: "What's one thing your manager could do differently to help you?", type: :text },
    "shout_out_employee_profile_id" => { label: "Is there a colleague you'd like to recognise for their help this year?", type: :colleague, optional_label: true },
    "shout_out_reason"   => { label: "Why would you like to recognise them?", type: :text },
    # 5. Next year
    "goals"                 => { label: "What are your top 2–3 goals for next year?", type: :text },
    "skills_to_develop"     => { label: "What skills or training would you like to develop?", type: :text },
    "career_direction"      => { label: "Where do you see your career going?", type: :text },
    "interested_in_more_responsibility" => { label: "Are you interested in taking on more responsibility?", type: :choice },
    "support_needed"        => { label: "How can the business support you in achieving your goals?", type: :text },
    "discuss_in_one_to_one" => { label: "Is there anything you'd like to discuss in your one-to-one?", type: :text }
  }.freeze

  COMPANY = {
    "recommend_score"          => { label: "On a scale of 0–10, how likely are you to recommend working here to a friend or family member?", type: :nps },
    "recommend_reason"         => { label: "Why did you give that score?", type: :text },
    "likes_most"               => { label: "What do you enjoy most about working here?", type: :text },
    "likes_least"              => { label: "What do you like least, or what would you change?", type: :text },
    "has_tools"                => { label: "Do you have all the tools, equipment and software you need?", type: :choice },
    "tools_missing"            => { label: "If not, what's missing?", type: :text },
    "management_suggestions"   => { label: "What should management do to make your working life better?", type: :text },
    "feels_informed"           => { label: "How well informed do you feel about what's happening in the company?", type: :rating },
    "sees_self_here_next_year" => { label: "Do you see yourself working here in a year's time?", type: :choice }
  }.freeze

  # Form steps, in the order the employee sees them. The company section comes
  # last, on the same page as Submit, so its answers are only ever sent with
  # the submit request and never saved as a draft linked to the employee.
  SECTIONS = [
    { key: "looking_back", title: "Looking back on your year",
      fields: %w[standout_moment proudest_work learned biggest_challenge frustrations do_differently] },
    { key: "wellbeing", title: "Your role and wellbeing",
      fields: %w[workload role_clarity feels_recognised work_life_balance outside_work_note] },
    { key: "manager", title: "Your manager and team",
      fields: %w[manager_support feedback_frequency manager_one_thing shout_out_employee_profile_id shout_out_reason] },
    { key: "next_year", title: "Looking ahead to next year",
      fields: %w[goals skills_to_develop career_direction interested_in_more_responsibility support_needed discuss_in_one_to_one] },
    { key: "company", title: "The company", fields: COMPANY.keys }
  ].freeze

  # Shown to the team manager. Section 3 ("manager") is HR only.
  MANAGER_VISIBLE_SECTIONS = %w[looking_back wellbeing next_year].freeze

  SUBMIT_REQUIRED = %w[proudest_work biggest_challenge goals support_needed
                       workload role_clarity feels_recognised work_life_balance manager_support].freeze

  PRIVACY_NOTICE = "Your manager and HR can see your answers about your work, your wellbeing and your plans. " \
                   "Your answers about the company are anonymous: they are stored without your name and only shown to HR as totals."
  HR_ONLY_NOTICE = "Only HR sees this section. Your manager does not."
  ANONYMOUS_SEND_NOTICE = "Your company feedback will be sent anonymously and can't be changed afterwards."

  module_function

  def label(field)
    (PERSONAL[field.to_s] || COMPANY[field.to_s])&.dig(:label) || field.to_s.humanize
  end

  def choice_label(field, value)
    CHOICES.dig(field.to_s, value.to_s)
  end

  def section(key)
    SECTIONS.find { |s| s[:key] == key.to_s }
  end
end
