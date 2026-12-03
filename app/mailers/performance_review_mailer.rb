# Sent to HR admins and team managers only, never to the reviewed employee.
# Emails carry no scores, notes or recommendations: only a name/count and a link.
class PerformanceReviewMailer < ApplicationMailer
  def cycle_opened(user, cycle, count, path)
    @user  = user
    @cycle = cycle
    @count = count
    @due   = cycle.manager_due_on.strftime("%-d %b %Y")
    @url   = absolute(path)
    mail to: user.email, subject: nestsave_subject("#{cycle.name}: #{count} #{'review'.pluralize(count)} to complete")
  end

  def review_submitted(user, review)
    @user   = user
    @review = review
    @url    = admin_performance_review_url(company_slug: review.company.slug, id: review.id)
    mail to: user.email, subject: nestsave_subject("A performance review is awaiting sign-off")
  end

  def review_reopened(user, review)
    @user   = user
    @review = review
    @url    = absolute(PerformanceReviews::Notifier.edit_link(review))
    mail to: user.email, subject: nestsave_subject("A performance review was sent back to you")
  end

  def reminder(user, review)
    @user   = user
    @review = review
    @due    = review.review_cycle.manager_due_on.strftime("%-d %b %Y")
    @url    = absolute(PerformanceReviews::Notifier.edit_link(review))
    mail to: user.email, subject: nestsave_subject("Reminder: a performance review is due #{@due}")
  end

  private

  def absolute(path)
    root_url.chomp("/") + path
  end
end
