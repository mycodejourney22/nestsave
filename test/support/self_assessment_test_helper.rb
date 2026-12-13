# Shared helpers for self-assessment tests.
#
# Fixtures give Studio A: Production (manager_a, emp_a1, emp_a2), Design
# (emp_other_team) and HR/super admin with no team. add_employees! tops teams up
# for the minimum-group-size tests without changing the shared fixtures.
module SelfAssessmentTestHelper
  SCORES = PerformanceReview::CRITERION_KEYS.index_with { |_| { "score" => "4" } }.freeze

  REQUIRED_ANSWERS = {
    "proudest_work" => "The spring campaign shoot", "biggest_challenge" => "Two big launches in one week",
    "goals" => "Learn video editing; lead a shoot", "support_needed" => "A video course",
    "workload" => "about_right", "role_clarity" => "4", "feels_recognised" => "3",
    "work_life_balance" => "4", "manager_support" => "5"
  }.freeze

  COMPANY_FEEDBACK = {
    "recommend_score" => "9", "recommend_reason" => "Great team", "likes_most" => "The people",
    "likes_least" => "Old laptops", "has_tools" => "partly", "tools_missing" => "A faster laptop",
    "management_suggestions" => "More updates", "feels_informed" => "3", "sees_self_here_next_year" => "yes"
  }.freeze

  def open_cycle!(cycle = review_cycles(:a_2026), user: users(:hr_a))
    result = PerformanceReviews::OpenCycleService.call(cycle: cycle, user: user)
    assert result.success?, result.error
    cycle.reload
  end

  def self_assessment_for(profile_key, cycle = review_cycles(:a_2026))
    cycle.self_assessments.find_by!(employee_profile: employee_profiles(profile_key))
  end

  def owner_of(sa)
    sa.employee_profile.company_membership.user
  end

  def save_draft!(sa, params = {})
    result = SelfAssessments::SaveDraftService.call(self_assessment: sa, user: owner_of(sa), params: params)
    assert result.success?, result.error
    sa.reload
  end

  def complete!(sa, company_feedback: {}, **extra)
    save_draft!(sa, REQUIRED_ANSWERS.merge("scores" => SCORES).merge(extra.stringify_keys))
    result = SelfAssessments::SubmitService.call(self_assessment: sa, user: owner_of(sa), company_feedback: company_feedback)
    assert result.success?, result.error
    sa.reload
  end

  # Creates `count` active employees in `team` (nil = no team). Returns their users.
  def add_employees!(count, team:, company: companies(:studio_a), prefix: "Extra")
    Array.new(count) do |i|
      n    = "#{prefix} #{team&.name || 'none'} #{i} #{SecureRandom.hex(3)}"
      user = User.create!(full_name: n, email: "#{n.parameterize}@example.test", password: "password123")
      m    = CompanyMembership.create!(company: company, user: user, role: "employee", status: "active", team: team)
      EmployeeProfile.create!(company_membership: m, team: team, employment_start_date: Date.new(2024, 1, 1),
                              job_title: "Assistant")
      user
    end
  end

  # Submits a self-assessment with company feedback for every pending one in `team`.
  def submit_feedback_for_team!(cycle, team, scores: [9])
    sas = cycle.self_assessments.pending.joins(:employee_profile).where(employee_profiles: { team_id: team&.id })
    sas.each_with_index do |sa, i|
      complete!(sa, company_feedback: COMPANY_FEEDBACK.merge("recommend_score" => scores[i % scores.size].to_s,
                                                             "likes_most" => "Comment #{i}"))
    end
  end
end
