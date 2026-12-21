require "test_helper"

class CheckIns::ReminderServiceTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper
  include OrgChartTestHelper
  include CheckInTestHelper

  setup do
    companies(:studio_b).update!(check_ins_enabled: false)
    @company = companies(:studio_a)
    @admin, @hr, @manager, @james, @lucy = users(:admin_a, :hr_a, :manager_a, :emp_a1, :emp_a2)
  end

  def run_on(date)
    travel_to(date) { CheckIns::ReminderService.call.value }
  end

  def jan(day) = Date.new(2027, 1, day)
  def feb(day) = Date.new(2027, 2, day)

  # What a run sent, as { user => titles }.
  def sent_on(date)
    before = Notification.pluck(:id)
    emails = enqueued_emails.size
    run_on(date)
    @emails = enqueued_emails.size - emails
    Notification.where.not(id: before).order(:title).group_by(&:user).transform_values { |n| n.map(&:title) }
  end

  def enqueued_emails = enqueued_jobs.select { |j| j["job_class"] == "ActionMailer::MailDeliveryJob" }

  test "on the 1st each manager gets one list, in-app and by email, once" do
    assert_equal({ @manager => ["You have 2 check-ins to hold in January: James Miller and Lucy Park."],
                   @admin   => ["You have 3 check-ins to hold in January: Hana HR, Michael Obi, and Tunde Manager."] }, sent_on(jan(1)))
    assert_equal 2, @emails
    assert_empty sent_on(jan(1))
    assert_empty sent_on(jan(2))
  end

  test "someone who joins early in the month gets one the next morning, but not from the 15th" do
    run_on(jan(1))
    travel_to(jan(4)) { add_person("Nia New", team: teams(:production)).employee_profile.update!(employment_start_date: jan(4)) }
    assert_equal({ @manager => ["You have 1 check-in to hold in January: Nia New."] }, sent_on(jan(5)))
    travel_to(jan(16)) { add_person("Old Start", team: teams(:production)) }
    assert_empty sent_on(jan(17))
  end

  test "the reminder day lists what's still due, once" do
    run_on(jan(1))
    travel_to(jan(10)) { log!(check_in_for(:emp_a1), @manager) }
    assert_empty sent_on(jan(14))
    travel_to(jan(15)) { confirm!(check_in_for(:emp_a1), @james) }
    assert_equal ["1 check-in still to hold this month: Lucy Park."], sent_on(jan(20))[@manager]
    assert_equal 2, @emails
    assert_empty sent_on(jan(20))
    assert_empty sent_on(jan(21))
  end

  test "the reminder day can be changed" do
    @company.update!(check_in_reminder_day: 10)
    run_on(jan(1))
    assert_empty sent_on(jan(9))
    assert_equal [@admin, @manager].to_set, sent_on(jan(10)).keys.to_set
    assert_not @company.update(check_in_reminder_day: 26)
  end

  test "3 days before the end there is one message per person, once, to the manager only" do
    [jan(1), jan(20)].each { |d| run_on(d) }
    assert_empty sent_on(jan(27))
    sent = sent_on(jan(28))
    assert_equal ["Last 3 days to hold your January check-in with James Miller.",
                  "Last 3 days to hold your January check-in with Lucy Park."], sent[@manager]
    assert_equal [@admin, @manager].to_set, sent.keys.to_set
    assert_empty sent_on(jan(29))
  end

  test "missed ones go to the manager and owner, and the monthly report matches Stats" do
    run_on(jan(1))
    travel_to(jan(10)) do
      confirm!(log!(check_in_for(:emp_a1), @manager), @james)
      [:hr_a, :manager_a, :emp_other_team].each { |k| log!(check_in_for(k), @admin) }
      confirm!(check_in_for(:manager_a), @manager)
      CheckIns::DisputeService.call(check_in: check_in_for(:hr_a), user: @hr, note: "Not true")
    end
    second = travel_to(jan(10)) { add_person("Second Super", role: "super_admin") }
    second.employee_profile.update!(employment_start_date: feb(20))

    sent = sent_on(feb(1))
    assert check_in_for(:emp_a2).missed?
    report = "January: 3 of 5 check-ins held (60%), 2 confirmed."
    assert_includes sent[@manager], "Missed: Tunde Manager and Lucy Park, January."
    assert_includes sent[@admin], "Missed: Tunde Manager and Lucy Park, January."
    assert_includes sent[@admin], report
    assert_equal [report], sent[second.user], "every super admin gets the report, only the owner gets each missed one"
    [@james, @lucy, @hr].each { |u| assert(sent.fetch(u, []).none? { |t| t.start_with?("Missed", "January") }) }

    body = Notification.find_by(user: @admin, title: report).body
    assert_equal "Missed: Tunde Manager and Lucy Park. Disputed: Sam Super and Hana HR.", body
    stats = CheckIns::Stats.new(@company, months: [JAN]).month(JAN)
    assert_equal [3, 5, 60, 2], [stats.done, stats.total, stats.rate, stats.confirmed]

    assert_empty sent_on(feb(1))
    assert_empty sent_on(feb(2)).values.flatten.grep(/Missed|January:/)
  end

  test "the report is nudged once after 5 days, in-app only" do
    run_on(jan(1))
    travel_to(jan(5)) { log!(check_in_for(:emp_a1), @manager) }
    assert_empty sent_on(jan(9))
    assert_equal({ @james => ["Please confirm your January check-in with Tunde Manager."] }, sent_on(jan(10)))
    assert_equal 0, @emails
    assert_empty sent_on(jan(11))
  end

  test "nothing about suspended people" do
    run_on(jan(1))
    cm(:emp_a1).update!(status: "suspended")
    assert_equal ["1 check-in still to hold this month: Lucy Park."], sent_on(jan(20))[@manager]
    assert_no_match "James", (sent_on(jan(28)).values + sent_on(feb(1)).values).flatten.join
  end

  test "a change of manager moves the reminders" do
    run_on(jan(1))
    cm(:manager_a).update!(status: "suspended")
    assert_equal({ @admin => ["You now hold the January check-in with James Miller and Lucy Park."] }, sent_on(jan(12)))
    assert_empty check_in_titles(@manager).grep(/still/)
    assert_equal [@admin], sent_on(jan(20)).keys
  end

  test "with no owner, a missing manager's reminders go to HR" do
    run_on(jan(1))
    [:manager_a, :admin_a].each { |k| cm(k).update!(status: "suspended") }
    sent = sent_on(jan(20))
    assert_equal [@hr], sent.keys
    assert_includes sent[@hr], "2 check-ins still to hold this month: James Miller and Lucy Park."
    assert_no_match "Hana HR", sent[@hr].join, "never about HR's own"
  end

  test "employees only ever hear about their own check-ins" do
    run_on(jan(1))
    travel_to(jan(2)) { [:emp_a1, :emp_a2].each { |k| log!(check_in_for(k), @manager) } }
    [jan(8), jan(20), jan(28), feb(1), feb(10)].each { |d| run_on(d) }
    assert_no_match "Lucy", check_in_titles(@james).join
    assert_no_match "James", check_in_titles(@lucy).join
  end

  test "turned off: nothing opens or is sent, and old ones aren't later called missed" do
    run_on(jan(1))
    @company.update!(check_ins_enabled: false)
    assert_empty sent_on(jan(20))
    assert_empty sent_on(feb(1))
    assert check_in_for(:emp_a1).cancelled?
    assert_equal 0, CheckIn.where(month: feb(1)).count
  end

  test "a run missed on the 1st catches up on the 2nd" do
    run_on(jan(1))
    sent = sent_on(feb(2))
    assert_includes sent[@manager], "Missed: Tunde Manager and Lucy Park, January."
    assert_includes sent[@admin], "January: 0 of 5 check-ins held (0%), 0 confirmed."
    assert_equal 1, sent[@manager].grep(/to hold in February/).size
  end

  test "the daily job is scheduled" do
    travel_to(jan(1)) { CheckInRemindersJob.perform_now }
    assert_equal 1, check_in_titles(@manager).size
    schedule = YAML.load_file(Rails.root.join("config/sidekiq.yml"))[:schedule]
    assert_equal({ "cron" => "0 7 * * *", "class" => "CheckInRemindersJob", "queue" => "scheduler" }, schedule["check_in_reminders"])
  end

  test "the email renders in both formats" do
    mail = CheckInMailer.notice(@james, @company, "A title", "A body", "/studio-a/check_ins")
    assert_equal "[NestSave] A title", mail.subject
    [mail.html_part, mail.text_part].each { |part| assert_match "/studio-a/check_ins", part.body.to_s }
  end
end
