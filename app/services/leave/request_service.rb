module Leave
  class RequestService
    def self.call(profile:, leave_type:, params:)
      new(profile, leave_type, params).call
    end

    def initialize(profile, leave_type, params)
      @profile    = profile
      @leave_type = leave_type
      @params     = params
    end

    def call
      ActiveRecord::Base.transaction do
        request = @profile.leave_requests.build(
          leave_type:    @leave_type,
          start_date:    @params[:start_date],
          end_date:      @params[:end_date],
          reason:        @params[:reason],
          status:        :pending,
          requested_at:  Time.current
        )
        # Saved with the request, and only if the request is valid.
        request.leave_balance = balance_for(request)
        return Result.failure(request.errors.full_messages.join(", ")) unless request.save
        notify_reviewers(request)
        Result.success(request)
      end
    rescue => e
      Result.failure(e.message)
    end

    private

    # The balance of the year the leave starts in, not the year it's requested in.
    def balance_for(request)
      return unless @leave_type.requires_balance? && request.start_date
      LeaveBalance.find_or_build(profile: @profile, leave_type: @leave_type, year: request.start_date.year)
    end

    def notify_reviewers(request)
      studio_manager = @profile.team && @profile.company.company_memberships
                          .active
                          .team_manager
                          .includes(:user)
                          .order(:created_at, :id) # the same manager the organogram shows
                          .find_by(team_id: @profile.team_id)

      reviewers = if studio_manager
        [studio_manager]
      else
        @profile.company.company_memberships
          .active
          .where(role: %w[hr_admin super_admin])
          .includes(:user)
      end

      reviewers.each do |m|
        PayrollMailer.leave_requested(m.user, request).deliver_later
        NotificationService.create(
          user:     m.user,
          company:  @profile.company,
          title:    "New leave request",
          body:     "#{@profile.full_name || "An employee"} requested #{request.total_days} day(s) of #{request.leave_type.name}",
          link:     "/#{@profile.company.slug}/admin/leave_requests",
          category: "leave",
          event:    "leave_requested"
        )
      end
    end
  end
end
