require "test_helper"

# Probation started 14 Sep 2026: month 1 due 14 Oct (window opens 7 Oct),
# month 2 due 14 Nov, final due 14 Dec (also the end date).
class Probations::ReminderServiceTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper
  include ActiveJob::TestHelper
  include ProbationTestHelper

  setup do
    @hr      = users(:hr_a)
    @admin   = users(:admin_a)
    @manager = users(:manager_a)
    travel_to(Date.new(2026, 9, 14)) { @probation = start_probation!(:emp_a1, starts_on: "2026-09-14") }
  end

  def run_on(date)
    travel_to(date) { Probations::ReminderService.call.value }
  end

  def titles_for(user)
    Notification.where(user: user, category: "probation").order(:created_at).pluck(:title)
  end

  test "the reviewer is told when the review window opens, once" do
    assert_equal 0, run_on(Date.new(2026, 10, 6))
    assert_equal 1, run_on(Date.new(2026, 10, 7))
    assert_equal ["Probation review due 14 Oct 2026: James Miller, month 1"], titles_for(@manager)
    assert @probation.reviews.first.reload.due?
    assert_empty titles_for(@hr)

    assert_no_difference -> { Notification.count } do
      assert_equal 0, run_on(Date.new(2026, 10, 7)), "running twice in a day sends nothing new"
      assert_equal 0, run_on(Date.new(2026, 10, 8))
    end
    assert_enqueued_email_with ProbationMailer, :notice,
      args: [@manager, companies(:studio_a), "Probation review due 14 Oct 2026: James Miller, month 1",
             "The month 1 review is open. Only you and HR will see it.",
             "/studio-a/manager/probation_reviews/#{@probation.reviews.first.id}/edit"]
  end

  test "due today goes to the reviewer" do
    run_on(Date.new(2026, 10, 7))
    run_on(Date.new(2026, 10, 14))
    assert_equal "Probation review due today: James Miller", titles_for(@manager).last
    assert_empty titles_for(@hr)
  end

  test "overdue reminders go to the reviewer and HR, then every 3 days" do
    run_on(Date.new(2026, 10, 15))
    overdue = "Overdue probation review: James Miller, month 1, due 14 Oct 2026"
    [@manager, @hr, @admin].each { |u| assert_equal [overdue], titles_for(u), u.full_name }
    assert_equal "/studio-a/admin/probations/#{@probation.id}", Notification.find_by!(user: @hr).link
    assert_match "/manager/probation_reviews/", Notification.find_by!(user: @manager).link

    run_on(Date.new(2026, 10, 15))
    run_on(Date.new(2026, 10, 16))
    run_on(Date.new(2026, 10, 17))
    assert_equal 1, titles_for(@manager).size

    run_on(Date.new(2026, 10, 18))
    assert_equal [overdue, overdue], titles_for(@manager)
    assert_equal 2, titles_for(@hr).size
    assert_no_employee_notifications
  end

  test "submitted reviews get no more reminders" do
    travel_to(Date.new(2026, 10, 10)) { submit_review!(@probation.reviews.first, user: @manager) }
    run_on(Date.new(2026, 10, 15))
    assert_empty titles_for(@manager)
  end

  test "HR is warned 14 days before the end, and after it with no decision" do
    travel_to(Date.new(2026, 11, 10)) do
      @probation.reviews.first(2).each { |r| r.update_columns(status: "submitted", submitted_at: Time.current) }
    end
    run_on(Date.new(2026, 11, 29))
    assert_empty titles_for(@hr)

    run_on(Date.new(2026, 11, 30))
    assert_equal ["James Miller's probation ends on 14 Dec 2026. Decide: confirm, extend or not confirmed."], titles_for(@hr)
    assert_equal titles_for(@hr), titles_for(@admin)
    assert_not_includes titles_for(@manager), titles_for(@hr).first

    run_on(Date.new(2026, 12, 1))
    assert_equal 1, titles_for(@hr).size

    run_on(Date.new(2026, 12, 14)) # final due today; decision still due
    assert_equal ["Probation review due today: James Miller"], titles_for(@manager).grep(/today/)

    run_on(Date.new(2026, 12, 15))
    ended = "James Miller's probation ended on 14 Dec 2026 with no decision."
    assert_includes titles_for(@hr), ended
    run_on(Date.new(2026, 12, 16))
    assert_equal 1, titles_for(@hr).count(ended)
    run_on(Date.new(2026, 12, 18))
    assert_equal 2, titles_for(@hr).count(ended)
  end

  test "an extension gives a fresh 14-day warning for the new end date" do
    run_on(Date.new(2026, 11, 30))
    travel_to(Date.new(2026, 12, 1)) do
      Probations::ExtendService.call(probation: @probation, user: @hr, months: 1, reason: "x")
    end
    run_on(Date.new(2026, 12, 31))
    assert_includes titles_for(@hr), "James Miller's probation ends on 14 Jan 2027. Decide: confirm, extend or not confirmed."
  end

  test "the reviewer is worked out when the reminder is sent: team change and no reviewer" do
    other = travel_to(Date.new(2026, 9, 14)) { start_probation!(:emp_other_team, starts_on: "2026-09-14") }

    run_on(Date.new(2026, 10, 7))
    # Design has no manager, so HR gets Michael's reviewer reminder.
    assert_includes titles_for(@hr), "Probation review due 14 Oct 2026: Michael Obi, month 1"

    # Lucy becomes Design's manager: Michael's next review goes to her.
    company_memberships(:emp_a2).update!(role: "team_manager", team: teams(:design))
    run_on(Date.new(2026, 11, 7))
    assert_includes titles_for(users(:emp_a2)), "Probation review due 14 Nov 2026: Michael Obi, month 2"
    assert_not_includes titles_for(@hr), "Probation review due 14 Nov 2026: Michael Obi, month 2"
    assert other.reload.open?
  end

  test "left, cancelled, decided and suspended probations get nothing" do
    company_memberships(:emp_a1).update!(status: "left")
    assert @probation.reload.cancelled?

    suspended = travel_to(Date.new(2026, 9, 14)) { start_probation!(:emp_a2, starts_on: "2026-09-14") }
    company_memberships(:emp_a2).update!(status: "suspended")

    decided = travel_to(Date.new(2026, 9, 14)) { start_probation!(:emp_other_team, starts_on: "2026-09-14") }
    travel_to(Date.new(2026, 9, 20)) do
      Probations::DecideService.call(probation: decided, user: @hr, outcome: "confirmed", without_final_review: true)
    end

    [Date.new(2026, 10, 7), Date.new(2026, 10, 15), Date.new(2026, 12, 15)].each do |day|
      assert_equal 0, run_on(day)
    end
    assert_equal 0, Notification.where(category: "probation").where.not(event: "probation_decided").count
    assert suspended.reload.open?, "suspension doesn't cancel the probation"
  end

  test "the daily job runs the reminders and is scheduled" do
    travel_to(Date.new(2026, 10, 7)) { ProbationRemindersJob.perform_now }
    assert_equal 1, titles_for(@manager).size
    schedule = YAML.load_file(Rails.root.join("config/sidekiq.yml"))[:schedule]
    assert_equal({ "cron" => "0 7 * * *", "class" => "ProbationRemindersJob", "queue" => "scheduler" },
                 schedule["probation_reminders"])
  end
end
