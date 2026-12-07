# Emails to job applicants. They carry the company's name, never NestSave
# branding, and never any internal notes, ratings or reasons.
class RecruitmentMailer < ApplicationMailer
  def application_received(application)
    setup(application)
    mail to: @candidate.email, from: from_address,
         subject: "We've received your application for #{@role}"
  end

  def application_unsuccessful(application)
    setup(application)
    mail to: @candidate.email, from: from_address,
         subject: "Your application for #{@role} at #{@company.name}"
  end

  private

  def setup(application)
    @application     = application
    @candidate       = application.candidate
    @company         = application.company
    @role            = application.opening_title_with_studio || "a role"
    @applicant_email = true
  end

  # Keep the configured sender address but show the company's name.
  def from_address
    address = Mail::Address.new(ENV["MAILER_FROM"].presence || "no-reply@nestsave.app")
    address.display_name = @company.name
    address.format
  rescue Mail::Field::ParseError
    ENV["MAILER_FROM"]
  end
end
