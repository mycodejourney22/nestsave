# Sent to HR admins, super admins and team managers only, never to the
# employee on probation. Emails carry no written notes: the submission email
# has the summary (progress, average, recommendation); concerns stay in the app.
class ProbationMailer < ApplicationMailer
  def review_submitted(user, review)
    @user   = user
    @review = review
    @url    = absolute(Probations::Notifier.admin_review_link(review))
    mail to: user.email,
         subject: nestsave_subject("Probation review submitted: #{review.full_name}, #{review.label}")
  end

  # Reminders, extensions, outcomes and sent-back reviews.
  def notice(user, company, title, body, path)
    @user    = user
    @company = company
    @title   = title
    @body    = body
    @url     = absolute(path)
    mail to: user.email, subject: nestsave_subject(title)
  end

  private

  def absolute(path)
    root_url.chomp("/") + path
  end
end
