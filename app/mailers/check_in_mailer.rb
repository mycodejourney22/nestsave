# Monthly check-in messages. Emails never carry check-in notes: the only text
# someone wrote is a dispute note, sent to the manager and the owner.
class CheckInMailer < ApplicationMailer
  def notice(user, company, title, body, path)
    @user    = user
    @company = company
    @title   = title
    @body    = body
    @url     = root_url.chomp("/") + path
    mail to: user.email, subject: nestsave_subject(title)
  end
end
