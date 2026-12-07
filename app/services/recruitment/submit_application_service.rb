module Recruitment
  # Public careers-page submission. Finds or creates the candidate, creates the
  # application (or attaches the new CV to an existing one for the same opening),
  # records consent, emails the applicant and notifies HR in-app.
  class SubmitApplicationService
    def self.call(**args) = new(**args).call

    # params: first_name, last_name, email, phone, linkedin_url, cover_letter, team_id
    def initialize(company:, opening:, params:, cv:, consent:)
      @company = company
      @opening = opening
      @params  = params.to_h.symbolize_keys
      @cv      = cv
      @consent = ActiveModel::Type::Boolean.new.cast(consent)
    end

    def call
      errors = []
      errors << "Please agree to us keeping your details and CV." unless @consent
      errors << "Please upload your CV." if @cv.blank?
      if @opening&.cover_letter_required? && @params[:cover_letter].to_s.strip.blank?
        errors << "Please add a cover letter."
      end

      team = StudioChoice.resolve(@opening, @params[:team_id])
      errors << "Please choose the studio you're applying to." if team.nil? && StudioChoice.required?(@opening)

      candidate = CandidateFinder.find_or_build(@company, @params)
      errors.concat(candidate.errors.full_messages) unless candidate.valid?
      return Result.failure(errors) if errors.any?

      application = nil
      repeat = false
      ActiveRecord::Base.transaction do
        candidate.consent_given_at = Time.current
        CandidateFinder.extend_retention(candidate, @company)
        candidate.save!

        existing = @opening && JobApplication.kept.find_by(job_opening: @opening, candidate: candidate)
        if existing
          repeat = true
          application = existing
          application.require_cv = true
          application.cv.attach(@cv)
          application.cover_letter = cover_letter if cover_letter.present?
          moved = team && application.team_id != team.id
          application.team = team if team
          application.save!
          application.notes.create!(body: "Applied again through the careers page on " \
                                          "#{Date.current.strftime('%-d %b %Y')}. The CV was replaced with the new one." +
                                          (moved ? " Now applying to #{team.name}." : ""))
        else
          application = JobApplication.new(
            company: @company, candidate: candidate, job_opening: @opening, team: team,
            source: "careers_page", stage: "new", stage_changed_at: Time.current,
            cover_letter: cover_letter, require_cv: true
          )
          application.cv.attach(@cv)
          application.save!
          application.stage_changes.create!(from_stage: nil, to_stage: "new", note: "consent given")
        end
      end

      RecruitmentMailer.application_received(application).deliver_later
      Notifier.new_application(application) unless repeat
      Result.success(application)
    rescue ActiveRecord::RecordInvalid => e
      Result.failure(e.record.errors.full_messages)
    rescue ActiveRecord::RecordNotUnique
      Result.failure(["We couldn't save your application. Please try again."])
    end

    private

    def cover_letter
      return nil if @opening&.cover_letter_hidden?
      @params[:cover_letter].to_s.strip.presence
    end
  end
end
