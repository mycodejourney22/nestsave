require "test_helper"

class Okrs::OkrServicesTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper
  include ActiveJob::TestHelper

  setup do
    travel_to Date.new(2027, 1, 15)
    @admin   = users(:admin_a)
    @hr      = users(:hr_a)
    @manager = users(:manager_a)
    @period  = okr_periods(:a_q1)
    @company_obj = objectives(:a_company_active)
  end

  teardown { travel_back }

  def save(objective, membership_key, params)
    Okrs::SaveObjectiveService.call(objective: objective, membership: company_memberships(membership_key),
                                    user: company_memberships(membership_key).user, params: params)
  end

  def kr_row(title, start = 0, target = 10, type: "number")
    { title: title, metric_type: type, start_value: start.to_s, target_value: target.to_s }
  end

  def assert_no_employee_notifications
    ids = CompanyMembership.where(role: "employee").pluck(:user_id)
    assert_equal 0, Notification.where(user_id: ids).count, "An employee got an OKR notification"
  end

  # ── Progress maths ─────────────────────────────────────────────

  test "progress for increase targets, decrease targets and clamping" do
    assert_equal 50,  KeyResult.progress_between(38, 60, 49).to_f
    assert_equal 50,  KeyResult.progress_between(10, 6, 8).to_f, "reduce target: 10 -> 6 days, now 8"
    assert_equal 25,  KeyResult.progress_between(10, 6, 9).to_f
    assert_equal 0,   KeyResult.progress_between(10, 6, 12).to_f, "worse than the start clamps to 0"
    assert_equal 100, KeyResult.progress_between(10, 6, 4).to_f, "beyond the target clamps to 100"
    assert_equal 0,   KeyResult.progress_between(38, 60, 20).to_f
    assert_equal 100, KeyResult.progress_between(38, 60, 75).to_f
    assert_equal 47.06, KeyResult.progress_between(78, 95, 86).to_f
  end

  test "milestones are 0 or 100, and the objective averages its key results" do
    kr = @company_obj.key_results.create!(company: companies(:studio_a), title: "Launch referrals", metric_type: "milestone")
    assert_equal 0, kr.progress.to_f
    kr.update!(completed: true)
    assert_equal 100, kr.progress.to_f

    @company_obj.recalculate_progress!
    assert_equal ((47.06 + 25 + 100) / 3).round(2), @company_obj.reload.progress.to_f
  end

  test "a target equal to the start is invalid" do
    kr = KeyResult.new(objective: @company_obj, company: companies(:studio_a), title: "x", start_value: 5, target_value: 5)
    assert_not kr.valid?
    assert_includes kr.errors[:target_value], "must be different from the start value"
  end

  # ── Linking and ownership rules ────────────────────────────────

  test "an individual objective can only support a company objective in the same company and period" do
    obj = objectives(:a_manager_individual)

    obj.parent_objective = objectives(:a_hr_individual)
    assert_not obj.valid?, "can't link to another individual objective"

    q2 = OkrPeriod.create!(company: companies(:studio_a), name: "Q2 2027", starts_on: "2027-04-01", ends_on: "2027-06-30")
    other_period = Objective.create!(company: companies(:studio_a), okr_period: q2, level: "company",
                                     owner_membership: company_memberships(:admin_a), title: "Q2 goal")
    obj.parent_objective = other_period
    assert_not obj.valid?, "can't link to a company objective in another period"

    obj.parent_objective = objectives(:b_company_active)
    assert_not obj.valid?, "can't link to another company's objective"

    obj.parent_objective = @company_obj
    assert obj.valid?
  end

  test "owners must match the level" do
    hr_company = Objective.new(company: companies(:studio_a), okr_period: @period, level: "company",
                               owner_membership: company_memberships(:hr_a), title: "x")
    assert_not hr_company.valid?
    admin_individual = Objective.new(company: companies(:studio_a), okr_period: @period, level: "individual",
                                     owner_membership: company_memberships(:admin_a), title: "x")
    assert_not admin_individual.valid?
    employee = Objective.new(company: companies(:studio_a), okr_period: @period, level: "individual",
                             owner_membership: company_memberships(:emp_a1), title: "x")
    assert_not employee.valid?
  end

  # ── SaveObjectiveService ───────────────────────────────────────

  test "saving sets the level from the role, ignores blank rows and caps key results at 5" do
    result = save(Objective.new, :manager_a,
                  title: "Faster delivery", okr_period_id: @period.id, parent_objective_id: @company_obj.id,
                  key_results: { "0" => kr_row("Shoots delivered in 7 days", 60, 90),
                                 "1" => { title: "", metric_type: "number", start_value: "", target_value: "" } })
    assert result.success?, result.error
    obj = result.value
    assert obj.individual?
    assert obj.draft?
    assert_equal company_memberships(:manager_a), obj.owner_membership
    assert_equal 1, obj.key_results.count
    assert_equal @company_obj, obj.parent_objective

    company = save(Objective.new, :admin_a, title: "Company goal", okr_period_id: @period.id, parent_objective_id: @company_obj.id)
    assert company.value.company?
    assert_nil company.value.parent_objective_id

    six = (1..6).to_h { |i| [i.to_s, kr_row("KR #{i}")] }
    too_many = save(Objective.new, :manager_a, title: "Too much", okr_period_id: @period.id, key_results: six)
    assert too_many.failure?
    assert_match "at most 5", too_many.error
    assert_nil Objective.find_by(title: "Too much")
  end

  test "editing adds, changes and removes key results, and changing the period clears the link" do
    obj = objectives(:a_manager_individual)
    kr  = key_results(:a_manager_turnaround)
    q2 = OkrPeriod.create!(company: companies(:studio_a), name: "Q2 2027", starts_on: "2027-04-01", ends_on: "2027-06-30")

    result = save(obj, :manager_a, okr_period_id: q2.id,
                  key_results: { "0" => { id: kr.id, title: kr.title, metric_type: "number", start_value: "10", target_value: "5" },
                                 "1" => kr_row("Editors trained", 0, 2) })
    assert result.success?, result.error
    obj.reload
    assert_equal q2, obj.okr_period
    assert_nil obj.parent_objective_id
    assert_equal 40, kr.reload.progress.to_f, "10 -> 5, now 8"
    assert_equal 2, obj.key_results.count

    removed = save(obj, :manager_a, key_results: { "0" => { id: kr.id, _destroy: "1" } })
    assert removed.success?, removed.error
    assert kr.reload.deleted?
    assert_equal ["Editors trained"], obj.key_results.reload.map(&:title)

    last = obj.key_results.first
    refused = save(obj, :manager_a, key_results: { "0" => { id: last.id, _destroy: "1" } })
    assert refused.failure?, "an active objective keeps at least one key result"
  end

  # ── Activate ───────────────────────────────────────────────────

  test "activating needs 1 to 5 key results" do
    empty = save(Objective.new, :manager_a, title: "Empty", okr_period_id: @period.id).value
    result = Okrs::ActivateObjectiveService.call(objective: empty, user: @manager)
    assert result.failure?
    assert_match "at least 1 key result", result.error
    assert empty.reload.draft?
  end

  test "activating a company objective notifies HR and managers only" do
    draft = objectives(:a_company_draft)
    result = Okrs::ActivateObjectiveService.call(objective: draft, user: @admin)
    assert result.success?, result.error
    assert draft.reload.active?

    notes = Notification.where(event: "okr_company_objective_activated")
    assert_equal [@hr.id, @manager.id].sort, notes.pluck(:user_id).sort
    assert_equal "New company objective for Q1 2027: Build a team that stays", notes.first.title
    assert_no_employee_notifications
    assert_no_enqueued_emails
  end

  test "activating an individual objective notifies the super admin" do
    obj = save(Objective.new, :hr_a, title: "Cut hiring time", okr_period_id: @period.id,
               key_results: { "0" => kr_row("Days to hire", 40, 25) }).value
    assert Okrs::ActivateObjectiveService.call(objective: obj, user: @hr).success?
    note = Notification.find_by!(event: "okr_individual_objective_activated")
    assert_equal @admin.id, note.user_id
    assert_equal "Hana HR set an objective: Cut hiring time", note.title
    assert_no_employee_notifications
  end

  test "only the owner can activate an individual objective; any super admin a company one" do
    obj = save(Objective.new, :manager_a, title: "Mine", okr_period_id: @period.id,
               key_results: { "0" => kr_row("x") }).value
    assert Okrs::ActivateObjectiveService.call(objective: obj, user: @admin).failure?
    assert Okrs::ActivateObjectiveService.call(objective: obj, user: @hr).failure?
    assert Okrs::ActivateObjectiveService.call(objective: objectives(:a_company_draft), user: @hr).failure?
  end

  # ── Check-ins ──────────────────────────────────────────────────

  test "a check-in writes history and updates the key result and objective" do
    kr = key_results(:a_manager_turnaround)
    result = Okrs::CheckInService.call(key_result: kr, user: @manager, membership: company_memberships(:manager_a),
                                       value: "7.5", confidence: "at_risk", note: "Second editor started")
    assert result.success?, result.error

    check_in = result.value
    assert_equal [8, 7.5, "at_risk", "Second editor started"],
                 [check_in.previous_value.to_f, check_in.value.to_f, check_in.confidence, check_in.note]
    kr.reload
    assert_equal 7.5, kr.current_value.to_f
    assert kr.at_risk?
    assert_equal 62.5, kr.progress.to_f
    assert_equal 62.5, objectives(:a_manager_individual).reload.progress.to_f
    assert_raises(ActiveRecord::ReadOnlyRecord) { check_in.update!(note: "edited") }
  end

  test "milestone check-ins mark the key result done" do
    kr = @company_obj.key_results.create!(company: companies(:studio_a), title: "Launch referrals", metric_type: "milestone")
    result = Okrs::CheckInService.call(key_result: kr, user: @admin, membership: company_memberships(:admin_a),
                                       completed: "1", confidence: "on_track")
    assert result.success?, result.error
    assert kr.reload.completed?
    assert_equal 100, kr.progress.to_f
  end

  test "check-ins are owner only and refused on finished objectives and closed periods" do
    kr = key_results(:a_manager_turnaround)
    args = { key_result: kr, value: "7", confidence: "on_track" }
    assert Okrs::CheckInService.call(**args, user: @admin, membership: company_memberships(:admin_a)).failure?, "super admin can only view"
    assert Okrs::CheckInService.call(**args, user: @hr, membership: company_memberships(:hr_a)).failure?
    assert Okrs::CheckInService.call(key_result: key_results(:a_on_time), user: @hr, membership: company_memberships(:hr_a),
                                     value: "90", confidence: "on_track").failure?, "HR can't check in on company OKRs"
    assert Okrs::CheckInService.call(**args, user: @manager, membership: company_memberships(:manager_a), value: "abc").failure?

    done = Okrs::CompleteObjectiveService.call(objective: objectives(:a_manager_individual), user: @manager)
    assert done.success?, done.error
    assert Okrs::CheckInService.call(**args, user: @manager, membership: company_memberships(:manager_a)).failure?
    assert_equal 0, KeyResultCheckIn.count
  end

  test "closing a period is super admin only and makes its OKRs read-only" do
    assert Okrs::ClosePeriodService.call(period: @period, user: @hr).failure?
    assert Okrs::ClosePeriodService.call(period: @period, user: @admin).success?
    assert @period.reload.closed?

    obj = objectives(:a_manager_individual).reload
    assert obj.read_only?
    assert_equal 50, obj.progress.to_f, "keeps its final progress"
    assert save(obj, :manager_a, title: "Changed").failure?
    assert Okrs::CheckInService.call(key_result: key_results(:a_manager_turnaround), user: @manager,
                                     membership: company_memberships(:manager_a), value: "6", confidence: "on_track").failure?
    assert save(Objective.new, :manager_a, title: "New", okr_period_id: @period.id).failure?
  end

  test "completed and cancelled objectives are read-only" do
    assert Okrs::CancelObjectiveService.call(objective: @company_obj, user: @hr).failure?
    assert Okrs::CancelObjectiveService.call(objective: @company_obj, user: @admin).success?
    assert @company_obj.reload.cancelled?
    assert @company_obj.read_only?
    assert Okrs::CompleteObjectiveService.call(objective: @company_obj, user: @admin).failure?

    # Linked individual objectives keep working and say the parent was removed.
    linked = objectives(:a_manager_individual).reload
    assert linked.supported_objective_removed?
    assert Okrs::CheckInService.call(key_result: key_results(:a_manager_turnaround), user: @manager,
                                     membership: company_memberships(:manager_a), value: "7", confidence: "on_track").success?
  end

  test "periods: quick-create suggestions and date validation" do
    assert_equal ["Q2 2027", Date.new(2027, 4, 1), Date.new(2027, 6, 30)],
                 OkrPeriod.next_quarter(companies(:studio_a)).then { |p| [p.name, p.starts_on, p.ends_on] }
    assert_equal "2027", OkrPeriod.full_year(companies(:studio_a)).name
    bad = OkrPeriod.new(company: companies(:studio_a), name: "Bad", starts_on: "2027-03-01", ends_on: "2027-02-01")
    assert_not bad.valid?
    dup = OkrPeriod.new(company: companies(:studio_a), name: "q1 2027", starts_on: "2027-01-01", ends_on: "2027-03-31")
    assert_not dup.valid?
    assert OkrPeriod.new(company: companies(:studio_b), name: "Q2 2027", starts_on: "2027-04-01", ends_on: "2027-06-30").valid?
  end

  test "the default period is the current one that ends first" do
    OkrPeriod.create!(company: companies(:studio_a), name: "2027", starts_on: "2027-01-01", ends_on: "2027-12-31")
    assert_equal @period, OkrPeriod.default_for(companies(:studio_a))
  end
end
