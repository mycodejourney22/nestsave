module Recruitment
  # HR only. Any stage can move to any other; every move is recorded.
  class MoveStageService
    def self.call(**args) = new(**args).call

    def initialize(application:, user:, to_stage:, reason: nil, note: nil, send_email: false)
      @application = application
      @user        = user
      @to          = to_stage.to_s
      @reason      = reason.presence
      @note        = note.to_s.strip.presence
      @send_email  = ActiveModel::Type::Boolean.new.cast(send_email)
    end

    def call
      return Result.failure("Choose a stage from the list.") unless JobApplication::STAGES.key?(@to)
      return Result.failure("The application is already #{@application.stage_label}.") if @to == @application.stage
      if @to == "unsuccessful" && !JobApplication::REJECTION_REASONS.key?(@reason)
        return Result.failure("Choose a reason before marking the application unsuccessful.")
      end

      from = @application.stage
      ActiveRecord::Base.transaction do
        attrs = { stage: @to, stage_changed_at: Time.current }
        if @to == "unsuccessful"
          attrs.merge!(rejection_reason: @reason, rejection_note: @note)
        else
          attrs.merge!(rejection_reason: nil, rejection_note: nil)
        end
        @application.update!(attrs)
        @application.stage_changes.create!(from_stage: from, to_stage: @to, changed_by: @user.id, note: @note)

        if %w[unsuccessful withdrawn].include?(@to)
          candidate = @application.candidate
          candidate.update!(retain_until: Date.current + @application.company.candidate_retention_months.months)
        end
      end

      if @to == "unsuccessful" && @send_email
        RecruitmentMailer.application_unsuccessful(@application).deliver_later
      end
      Result.success(@application)
    rescue ActiveRecord::RecordInvalid => e
      Result.failure(e.record.errors.full_messages.to_sentence)
    end
  end
end
