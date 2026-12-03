module Recruitment
  # Creates an interview, moves the application to Interviewing if it is earlier
  # in the pipeline, and notifies the interviewer in-app. No email to the candidate.
  class ScheduleInterviewService
    EARLIER_STAGES = %w[new shortlisted].freeze

    # HR users plus the manager(s) of the opening's team.
    def self.eligible_interviewers(application)
      company = application.company
      scope = company.company_memberships.active.where(role: %w[hr_admin super_admin])
      team_id = application.job_opening&.team_id
      if team_id
        scope = scope.or(company.company_memberships.active.where(role: "team_manager", team_id: team_id))
      end
      scope.includes(:user, :employee_profile).select(&:user).sort_by(&:display_name)
    end

    def self.call(**args) = new(**args).call

    # params: scheduled_at, mode, location_or_link, interviewer_id
    def initialize(application:, user:, params:)
      @application = application
      @user        = user
      @params      = params.to_h.symbolize_keys
    end

    def call
      allowed = self.class.eligible_interviewers(@application).map(&:user_id)
      if @params[:interviewer_id].present? && !allowed.include?(@params[:interviewer_id])
        return Result.failure("Choose an interviewer from the list.")
      end

      interview = nil
      ActiveRecord::Base.transaction do
        interview = @application.interviews.create!(
          scheduled_at:     parse_time(@params[:scheduled_at]),
          mode:             @params[:mode].presence || "video",
          location_or_link: @params[:location_or_link].to_s.strip.presence,
          interviewer_id:   @params[:interviewer_id].presence
        )

        if EARLIER_STAGES.include?(@application.stage)
          result = MoveStageService.call(application: @application, user: @user, to_stage: "interviewing",
                                         note: "Interview scheduled")
          raise ActiveRecord::Rollback unless result.success?
        end
      end
      return Result.failure("The interview could not be saved.") unless interview&.persisted?

      Notifier.interview_scheduled(interview) if interview.interviewer_id && interview.interviewer_id != @user.id
      Result.success(interview)
    rescue ActiveRecord::RecordInvalid, ArgumentError => e
      Result.failure(e.respond_to?(:record) ? e.record.errors.full_messages.to_sentence : e.message)
    end

    private

    # datetime-local values have no zone: read them in the company's time zone.
    def parse_time(value)
      return value unless value.is_a?(String)
      return nil if value.blank?
      Time.find_zone(@application.company.timezone)&.parse(value) || Time.zone.parse(value)
    end
  end
end
