module Recruitment
  # HR adds a CV that came by email, referral, agency or in person.
  # Same find-or-create logic as the careers page; no email to the candidate.
  class AddCandidateService
    def self.call(**args) = new(**args).call

    # params: first_name, last_name, email, phone, job_opening_id, team_id, stage, source, source_detail, note, consent
    def initialize(company:, user:, params:, cv: nil)
      @company = company
      @user    = user
      @params  = params.to_h.symbolize_keys
      @cv      = cv
    end

    def call
      errors = []
      errors << "Please confirm the candidate has agreed to us keeping their CV." unless consent?

      opening = nil
      if @params[:job_opening_id].present?
        opening = @company.job_openings.where.not(status: "draft").find_by(id: @params[:job_opening_id])
        errors << "Choose a job opening from the list." unless opening
      end
      team = StudioChoice.resolve(opening, @params[:team_id])
      errors << "Choose the studio they're applying to." if team.nil? && StudioChoice.required?(opening)

      stage = @params[:stage].presence || "new"
      errors << "Choose a starting stage from the list." unless JobApplication::STARTING_STAGES.include?(stage)
      source = @params[:source].presence || "other"
      errors << "Choose where the CV came from." unless JobApplication::HR_SOURCES.include?(source)

      candidate = CandidateFinder.find_or_build(@company, @params)
      errors.concat(candidate.errors.full_messages) unless candidate.valid?
      return Result.failure(errors) if errors.any?

      application = nil
      ActiveRecord::Base.transaction do
        candidate.consent_given_at = Time.current
        CandidateFinder.extend_retention(candidate, @company)
        candidate.save!

        existing = opening && JobApplication.kept.find_by(job_opening: opening, candidate: candidate)
        if existing
          application = existing
          application.cv.attach(@cv) if @cv.present?
          application.team = team if team
          application.save!
          application.notes.create!(author: @user, body: "CV added again by HR (#{JobApplication::SOURCES[source]}).")
        else
          application = JobApplication.new(
            company: @company, candidate: candidate, job_opening: opening, team: team,
            source: source, source_detail: @params[:source_detail].to_s.strip.presence,
            stage: stage, stage_changed_at: Time.current, added_by: @user.id
          )
          application.cv.attach(@cv) if @cv.present?
          application.save!
          application.stage_changes.create!(from_stage: nil, to_stage: stage, changed_by: @user.id)
        end

        note = @params[:note].to_s.strip
        application.notes.create!(author: @user, body: note) if note.present?
      end

      Result.success(application)
    rescue ActiveRecord::RecordInvalid => e
      Result.failure(e.record.errors.full_messages)
    rescue ActiveRecord::RecordNotUnique
      Result.failure(["This candidate was just added by someone else. Please check the candidates list."])
    end

    private

    def consent?
      ActiveModel::Type::Boolean.new.cast(@params[:consent])
    end
  end
end
