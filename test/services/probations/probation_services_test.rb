require "test_helper"

class Probations::ProbationServicesTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper
  include ActiveJob::TestHelper
  include ProbationTestHelper

  setup do
    @hr      = users(:hr_a)
    @admin   = users(:admin_a)
    @manager = users(:manager_a)
    ActionMailer::Base.deliveries.clear
  end

  # ── StartService ───────────────────────────────────────────────

  test "starting a probation creates month 1, month 2 and a final month 3 review" do
    travel_to Date.new(2026, 9, 14) do
      probation = start_probation!(:emp_a1, starts_on: "2026-09-14")

      assert_equal "in_progress", probation.status
      assert_equal Date.new(2026, 12, 14), probation.ends_on
      assert_equal Date.new(2026, 12, 14), probation.original_ends_on
      reviews = probation.reviews.reload
      assert_equal [1, 2, 3], reviews.map(&:month_number)
      assert_equal [Date.new(2026, 10, 14), Date.new(2026, 11, 14), Date.new(2026, 12, 14)], reviews.map(&:due_on)
      assert_equal [false, false, true], reviews.map(&:final)
      assert reviews.all?(&:upcoming?)
      assert_equal @hr.id, probation.created_by
    end
  end

  test "start dates use Date month arithmetic, clamping at month end" do
    travel_to Date.new(2027, 1, 31) do
      probation = start_probation!(:emp_a1, starts_on: "2027-01-31")
      assert_equal Date.new(2027, 2, 28), probation.reviews.first.due_on
      assert_equal Date.new(2027, 4, 30), probation.ends_on
    end
  end

  test "a future start date schedules reviews from that date and leaves them upcoming" do
    travel_to Date.new(2026, 12, 10) do
      probation = start_probation!(:emp_a1, starts_on: "2027-01-05")
      assert_equal Date.new(2027, 2, 5), probation.reviews.first.due_on
      assert probation.reviews.all?(&:upcoming?)
    end
  end

  test "contractors, people who left and people already on probation can't start one" do
    travel_to Date.new(2026, 12, 10) do
      employee_profiles(:emp_a2).update!(employment_type: "contractor")
      result = Probations::StartService.call(profile: employee_profiles(:emp_a2), user: @hr)
      assert result.failure?
      assert_match "Contractors", result.error

      company_memberships(:emp_other_team).update!(status: "left")
      assert Probations::StartService.call(profile: employee_profiles(:emp_other_team), user: @hr).failure?

      start_probation!(:emp_a1, starts_on: "2026-12-01")
      again = Probations::StartService.call(profile: employee_profiles(:emp_a1), user: @hr)
      assert again.failure?
      assert_match "already on probation", again.error
      assert_equal 1, Probation.where(employee_profile: employee_profiles(:emp_a1)).count
    end
  end

  test "a rehired employee gets a new probation and the old one stays as history" do
    travel_to Date.new(2026, 12, 10) do
      old = start_probation!(:emp_a1, starts_on: "2026-12-01")
      Probations::CancelService.call(probation: old, user: @hr, reason: "Left after a week")
      fresh = start_probation!(:emp_a1, starts_on: "2026-12-08")
      assert old.reload.cancelled?
      assert fresh.open?
    end
  end

  # ── ExtendService ──────────────────────────────────────────────

  test "extending by 2 after month 3 adds a month 4 review and a final month 5 review" do
    travel_to Date.new(2026, 12, 10) do
      probation = start_probation!(:emp_a1, starts_on: "2026-09-14")
      result = Probations::ExtendService.call(probation: probation, user: @hr, months: "2", reason: "Timekeeping")
      assert result.success?, result.error

      probation.reload
      assert probation.extended?
      assert_equal Date.new(2027, 2, 14), probation.ends_on
      assert_equal Date.new(2026, 12, 14), probation.original_ends_on
      reviews = probation.reviews
      assert_equal [1, 2, 3, 4, 5], reviews.map(&:month_number)
      assert_equal [false, false, false, false, true], reviews.map(&:final), "the unfinished month 3 final becomes regular"
      assert_equal Date.new(2027, 1, 14), reviews[3].due_on
      assert_equal Date.new(2027, 2, 14), reviews[4].due_on

      ext = probation.extensions.sole
      assert_equal [2, Date.new(2026, 12, 14), Date.new(2027, 2, 14), "Timekeeping", @hr.id],
                   [ext.months, ext.previous_ends_on, ext.new_ends_on, ext.reason, ext.extended_by]
    end
  end

  test "extending by 1 or 3 months adds the right reviews" do
    travel_to Date.new(2026, 12, 10) do
      one = start_probation!(:emp_a1, starts_on: "2026-09-14")
      Probations::ExtendService.call(probation: one, user: @hr, months: 1, reason: "x")
      assert_equal [false, false, false, true], one.reload.reviews.map(&:final)
      assert_equal Date.new(2027, 1, 14), one.ends_on

      three = start_probation!(:emp_a2, starts_on: "2026-09-14")
      Probations::ExtendService.call(probation: three, user: @hr, months: 3, reason: "x")
      assert_equal [4, 5, 6], three.reload.reviews.map(&:month_number).last(3)
      assert_equal 6, three.final_review.month_number
      assert_equal Date.new(2027, 3, 14), three.ends_on
    end
  end

  test "a submitted final review stays final after an extension" do
    travel_to Date.new(2026, 12, 10) do
      probation = start_probation!(:emp_a1, starts_on: "2026-09-14")
      final = probation.reviews.last
      submit_review!(final, user: @manager, recommendation: "extend", recommended_extension_months: "1")

      Probations::ExtendService.call(probation: probation, user: @hr, months: 1, reason: "As recommended")
      reviews = probation.reload.reviews
      assert reviews[2].final?
      assert reviews[2].submitted?
      assert reviews[3].final?
      assert_equal reviews[3], probation.final_review
    end
  end

  test "extensions are capped at 3 months in total and need a reason" do
    travel_to Date.new(2026, 12, 10) do
      probation = start_probation!(:emp_a1, starts_on: "2026-09-14")

      no_reason = Probations::ExtendService.call(probation: probation, user: @hr, months: 1, reason: " ")
      assert no_reason.failure?
      assert_match "reason", no_reason.error

      bad = Probations::ExtendService.call(probation: probation, user: @hr, months: 4, reason: "x")
      assert bad.failure?

      assert Probations::ExtendService.call(probation: probation, user: @hr, months: 2, reason: "x").success?
      over = Probations::ExtendService.call(probation: probation.reload, user: @hr, months: 2, reason: "x")
      assert over.failure?
      assert_match "1 more month", over.error
      assert Probations::ExtendService.call(probation: probation.reload, user: @hr, months: 1, reason: "x").success?
      assert Probations::ExtendService.call(probation: probation.reload, user: @hr, months: 1, reason: "x").failure?

      assert_equal 3, probation.reload.extended_months
      assert_equal Date.new(2027, 3, 14), probation.ends_on
      assert_equal 2, probation.extensions.count
    end
  end

  test "only HR can extend, and the reviewer is told the new dates" do
    travel_to Date.new(2026, 12, 10) do
      probation = start_probation!(:emp_a1, starts_on: "2026-09-14")
      assert Probations::ExtendService.call(probation: probation, user: @manager, months: 1, reason: "x").failure?

      assert Probations::ExtendService.call(probation: probation, user: @hr, months: 1, reason: "x").success?
      note = Notification.find_by!(user: @manager, event: "probation_extended")
      assert_equal "James Miller's probation was extended to 14 Jan 2027. Next review due 14 Oct 2026.", note.body
      assert_no_employee_notifications
    end
  end

  # ── DecideService ──────────────────────────────────────────────

  test "confirming skips the remaining reviews and changes nothing else" do
    travel_to Date.new(2026, 12, 10) do
      probation  = start_probation!(:emp_a1, starts_on: "2026-09-14")
      membership = company_memberships(:emp_a1)
      profile    = employee_profiles(:emp_a1)
      before     = [membership.reload.attributes, profile.reload.attributes]

      refused = Probations::DecideService.call(probation: probation, user: @hr, outcome: "confirmed")
      assert refused.failure?
      assert_match "Confirm without a final review", refused.error

      result = Probations::DecideService.call(probation: probation, user: @hr, outcome: "confirmed",
                                              without_final_review: "1")
      assert result.success?, result.error
      probation.reload
      assert probation.confirmed?
      assert probation.confirmed_without_final_review?
      assert_equal @hr.id, probation.decided_by
      assert probation.reviews.all?(&:skipped?)
      assert_equal before, [membership.reload.attributes, profile.reload.attributes]
      assert_match "confirmed", Notification.find_by!(user: @manager, event: "probation_decided").body
      assert_no_employee_notifications
    end
  end

  test "not confirmed needs a note, and only HR can decide" do
    travel_to Date.new(2026, 12, 10) do
      probation = start_probation!(:emp_a1, starts_on: "2026-09-14")
      assert Probations::DecideService.call(probation: probation, user: @manager, outcome: "confirmed", without_final_review: true).failure?
      assert Probations::DecideService.call(probation: probation, user: @hr, outcome: "not_confirmed").failure?
      assert Probations::DecideService.call(probation: probation, user: @hr, outcome: "promoted").failure?

      result = Probations::DecideService.call(probation: probation, user: @hr, outcome: "not_confirmed", note: "Missed shoots")
      assert result.success?, result.error
      assert probation.reload.not_confirmed?
      assert_equal "Missed shoots", probation.decision_note
      assert company_memberships(:emp_a1).reload.active?
      assert Probations::DecideService.call(probation: probation, user: @hr, outcome: "confirmed", without_final_review: true).failure?
    end
  end

  test "HR can't decide their own probation" do
    travel_to Date.new(2026, 12, 10) do
      probation = start_probation!(:hr_a, starts_on: "2026-09-14", user: @admin)
      result = Probations::DecideService.call(probation: probation, user: @hr, outcome: "confirmed", without_final_review: true)
      assert result.failure?
      assert Probations::DecideService.call(probation: probation, user: @admin, outcome: "confirmed", without_final_review: true).success?
    end
  end

  # ── CancelService / leaving ────────────────────────────────────

  test "an employee leaving cancels their probation and skips the remaining reviews" do
    travel_to Date.new(2026, 12, 10) do
      probation = start_probation!(:emp_a1, starts_on: "2026-11-01")
      company_memberships(:emp_a1).update!(status: "left")

      probation.reload
      assert probation.cancelled?
      assert_equal "Left the company", probation.decision_note
      assert probation.reviews.all?(&:skipped?)
    end
  end

  test "HR cancels with a reason" do
    travel_to Date.new(2026, 12, 10) do
      probation = start_probation!(:emp_a1, starts_on: "2026-11-01")
      assert Probations::CancelService.call(probation: probation, user: @hr, reason: "").failure?
      assert Probations::CancelService.call(probation: probation, user: @manager, reason: "x").failure?
      assert Probations::CancelService.call(probation: probation, user: @hr, reason: "Wrong start date").success?
      assert probation.reload.cancelled?
    end
  end

  # ── Save / submit ──────────────────────────────────────────────

  test "drafts can be partial; submitting needs every rating, progress and going well" do
    travel_to Date.new(2026, 10, 10) do
      review = start_probation!(:emp_a1, starts_on: "2026-09-14").reviews.first
      saved = Probations::SaveDraftService.call(review: review, user: @manager, params: { ratings: { "quality" => "4" } })
      assert saved.success?, saved.error
      assert review.reload.draft?
      assert_equal 4.0, review.average_rating

      result = Probations::SubmitService.call(review: review, user: @manager)
      assert result.failure?
      assert_match "Attendance & punctuality", result.error
      assert_match "Progress can't be blank", result.error
      assert_match "Going well can't be blank", result.error
      assert review.reload.draft?
    end
  end

  test "concerns are required unless things are on track" do
    travel_to Date.new(2026, 10, 10) do
      review = start_probation!(:emp_a1, starts_on: "2026-09-14").reviews.first
      Probations::SaveDraftService.call(review: review, user: @manager,
                                        params: complete_review_params(progress: "some_concerns"))
      result = Probations::SubmitService.call(review: review, user: @manager)
      assert result.failure?
      assert_match "Concerns can't be blank", result.error

      Probations::SaveDraftService.call(review: review, user: @manager, params: { concerns: "Slow on set-up" })
      assert Probations::SubmitService.call(review: review, user: @manager).success?
    end
  end

  test "final reviews need a recommendation, a reason, and months when extending" do
    travel_to Date.new(2026, 12, 10) do
      final = start_probation!(:emp_a1, starts_on: "2026-09-14").reviews.last
      Probations::SaveDraftService.call(review: final, user: @manager,
                                        params: complete_review_params.merge(recommendation: "extend"))
      result = Probations::SubmitService.call(review: final, user: @manager)
      assert result.failure?
      assert_match "Justification can't be blank", result.error
      assert_match "Recommended extension months can't be blank", result.error

      Probations::SaveDraftService.call(review: final, user: @manager,
                                        params: { recommended_extension_months: "2", justification: "Timekeeping" })
      assert Probations::SubmitService.call(review: final, user: @manager).success?
      assert_equal "Recommends: extend 2 months", final.reload.recommendation_label
    end
  end

  test "a review can't be written or submitted before its window opens" do
    travel_to Date.new(2026, 10, 6) do # month 1 is due 14 Oct, window opens 7 Oct
      review = start_probation!(:emp_a1, starts_on: "2026-09-14").reviews.first
      draft = Probations::SaveDraftService.call(review: review, user: @manager, params: complete_review_params)
      assert draft.failure?
      assert_match "opens on 7 Oct 2026", draft.error
      submit = Probations::SubmitService.call(review: review, user: @manager)
      assert submit.failure?
      assert review.reload.upcoming?
    end
  end

  test "submitted reviews are read-only until HR reopens them" do
    travel_to Date.new(2026, 10, 10) do
      review = submit_review!(start_probation!(:emp_a1, starts_on: "2026-09-14").reviews.first, user: @manager)
      assert Probations::SaveDraftService.call(review: review, user: @manager, params: { going_well: "Changed" }).failure?
      assert_raises(ActiveRecord::RecordInvalid) { review.update!(going_well: "Changed") }

      assert Probations::ReopenService.call(review: review, user: @manager, note: "x").failure?
      assert Probations::ReopenService.call(review: review, user: @hr, note: "").failure?
      assert Probations::ReopenService.call(review: review, user: @hr, note: "Add an example").success?
      assert review.reload.draft?
      assert_equal "Add an example", review.reopen_note
      assert Notification.exists?(user: @manager, event: "probation_review_reopened")
    end
  end

  test "submitting notifies every HR admin and super admin except the reviewer, with a report" do
    travel_to Date.new(2026, 10, 10) do
      review = start_probation!(:emp_a1, starts_on: "2026-09-14").reviews.first
      submit_review!(review, user: @manager, progress: "some_concerns", concerns: "Late twice")

      notes = Notification.where(event: "probation_review_submitted")
      assert_equal [@hr.id, @admin.id].sort, notes.pluck(:user_id).sort
      note = notes.find_by!(user: @hr)
      assert_equal "Probation review: James Miller, Month 1 of 3", note.title
      assert_equal "Some concerns · average 4.0 / 5 · Concerns: Late twice. Submitted by Tunde Manager.", note.body
      assert_equal "/studio-a/admin/probation_reviews/#{review.id}", note.link
      assert_enqueued_email_with ProbationMailer, :review_submitted, args: [@hr, review]
      assert_no_employee_notifications

      mail = ActionMailer::Base.deliveries.find { |m| m.to == [@hr.email] }
      assert_match "Some concerns", mail.text_part.body.to_s
      assert_no_match "Late twice", mail.text_part.body.to_s, "concerns stay in the app"
    end
  end

  test "when HR writes the review, the other HR admins get the report" do
    travel_to Date.new(2026, 10, 10) do
      review = start_probation!(:emp_other_team, starts_on: "2026-09-14").reviews.first # Design has no manager
      assert_equal :hr, Probations::Notifier.reviewer_role(review)
      submit_review!(review, user: @hr)
      assert_equal [@admin.id], Notification.where(event: "probation_review_submitted").pluck(:user_id)
    end
  end

  test "HR marks a submitted review as read" do
    travel_to Date.new(2026, 10, 10) do
      review = submit_review!(start_probation!(:emp_a1, starts_on: "2026-09-14").reviews.first, user: @manager)
      assert review.unread_by_hr?
      assert Probations::AcknowledgeService.call(review: review, user: @manager).failure?
      assert Probations::AcknowledgeService.call(review: review, user: @hr).success?
      assert_not review.reload.unread_by_hr?
      assert_equal @hr.id, review.hr_acknowledged_by
    end
  end

  # ── Reviewer ───────────────────────────────────────────────────

  test "the reviewer follows the team, and managers and HR are reviewed by HR" do
    travel_to Date.new(2026, 10, 10) do
      probation = start_probation!(:emp_a1, starts_on: "2026-09-14")
      assert_equal [@manager], Probations::Notifier.reviewers_for(probation)

      employee_profiles(:emp_a1).update!(team: teams(:design)) # Design has no manager
      assert_equal :hr, Probations::Notifier.reviewer_role(probation.reload)

      employee_profiles(:emp_a1).update!(team: teams(:production))
      company_memberships(:emp_a1).update!(role: "team_manager", team: teams(:production))
      assert_equal :hr, Probations::Notifier.reviewer_role(probation.reload), "a promoted manager is reviewed by HR"

      mgr = start_probation!(:manager_a, starts_on: "2026-09-14")
      reviewers = Probations::Notifier.reviewers_for(mgr)
      assert_not_includes reviewers, @manager, "nobody reviews themselves"
      assert_equal [@hr, @admin].map(&:id).sort, reviewers.map(&:id).sort
    end
  end

  # ── Reschedule ─────────────────────────────────────────────────

  test "changing the start date moves the dates until something is submitted" do
    travel_to Date.new(2026, 10, 15) do
      employee_profiles(:emp_a1).update!(employment_start_date: Date.new(2026, 9, 14))
      probation = start_probation!(:emp_a1, starts_on: nil)
      assert_equal Date.new(2026, 9, 14), probation.starts_on

      employee_profiles(:emp_a1).update!(employment_start_date: Date.new(2026, 9, 21))
      probation.reload
      assert_equal Date.new(2026, 9, 21), probation.starts_on
      assert_equal Date.new(2026, 12, 21), probation.ends_on
      assert_equal Date.new(2026, 10, 21), probation.reviews.first.due_on
      assert_not probation.start_date_mismatch?

      submit_review!(probation.reviews.first, user: @manager)
      employee_profiles(:emp_a1).update!(employment_start_date: Date.new(2026, 9, 1))
      probation.reload
      assert_equal Date.new(2026, 9, 21), probation.starts_on, "submitted reviews freeze the dates"
      assert probation.start_date_mismatch?
    end
  end

  # ── Backfill ───────────────────────────────────────────────────

  test "backfill only picks up active recent starters with no probation" do
    travel_to Date.new(2026, 12, 10) do
      employee_profiles(:emp_a1).update!(employment_start_date: Date.new(2026, 9, 14))          # eligible
      employee_profiles(:emp_a2).update!(employment_start_date: Date.new(2026, 11, 1))          # left
      company_memberships(:emp_a2).update!(status: "left")
      employee_profiles(:emp_other_team).update!(employment_start_date: Date.new(2026, 11, 1))  # contractor
      employee_profiles(:emp_other_team).update!(employment_type: "contractor")
      employee_profiles(:emp_b).update!(employment_start_date: Date.new(2026, 11, 20))          # already has one
      start_probation!(:emp_b, starts_on: "2026-11-20", user: users(:hr_b))
      employee_profiles(:manager_a).update!(employment_start_date: Date.new(2026, 8, 1))        # too long ago

      out = StringIO.new
      result = Probations::BackfillService.call(io: out)
      assert result.success?
      assert_equal [employee_profiles(:emp_a1).id], result.value.map(&:employee_profile_id)
      assert_match "Started probation for James Miller", out.string
      assert_match "1 probation created", out.string

      reviews = result.value.first.reviews
      assert_equal %w[due due due], reviews.map(&:status), "past-due reviews come in as due, so they show as overdue"
      assert reviews.first.overdue?

      assert_equal 0, Probations::BackfillService.call.value.size
    end
  end

  test "no probation service ever notifies an employee" do
    travel_to Date.new(2026, 12, 10) do
      probation = start_probation!(:emp_a1, starts_on: "2026-09-14")
      review = probation.reviews.last
      submit_review!(review, user: @manager)
      Probations::AcknowledgeService.call(review: review, user: @hr)
      Probations::ReopenService.call(review: review, user: @hr, note: "More")
      Probations::RemindService.call(review: review, user: @hr)
      Probations::ExtendService.call(probation: probation, user: @hr, months: 1, reason: "x")
      Probations::DecideService.call(probation: probation.reload, user: @hr, outcome: "not_confirmed", note: "x")
      assert_no_employee_notifications
    end
  end
end
