require "csv"

module Admin
  # Confidential: HR only. Every probation in the company (except the HR
  # user's own), and the outcome: confirm, extend or not confirmed.
  class ProbationsController < ApplicationController
    TABS = %w[needs_action open completed].freeze

    before_action :require_hr!
    before_action :set_probation, only: [:show, :extend_probation, :decide, :cancel]

    def index
      authorize Probation.new(company: @current_company)
      @today = Date.current
      all    = ProbationPolicy.visible_to(@current_membership)
                 .includes(:extensions, reviews: :reviewer, employee_profile: [:team, { company_membership: :user }])
                 .to_a
      @open      = all.select(&:open?).sort_by(&:ends_on)
      @completed = all.reject(&:open?).sort_by { |p| p.decided_at || p.updated_at }.reverse
      @needs     = (@open + @completed).select { |p| p.needs_action?(@today) }

      @stats = {
        open:       @open.size,
        extended:   @open.count(&:extended?),
        overdue:    @open.sum { |p| p.overdue_reviews(@today).size },
        decisions:  @open.count { |p| p.decision_due?(@today) },
        unread:     all.sum { |p| p.unread_reviews.size }
      }

      @tab   = params[:tab].presence_in(TABS) || "open"
      @teams = @current_company.teams.active.order(:name)
      @team_filter = params[:team_id].presence
      @probations  = filter_by_team({ "needs_action" => @needs, "open" => @open, "completed" => @completed }[@tab])
      @managers_by_team = managers_by_team

      respond_to do |format|
        format.html
        format.csv do
          send_data probations_csv(filter_by_team(all.sort_by(&:starts_on))),
                    filename: "probations-#{@today.iso8601}.csv", type: "text/csv"
        end
      end
    end

    def show
      authorize @probation
      @today = Date.current
      @managers_by_team = managers_by_team
    end

    def new
      authorize Probation.new(company: @current_company)
      @profiles = startable_profiles
      @selected = @profiles.find { |p| p.id == params[:employee_profile_id] }
    end

    def create
      authorize Probation.new(company: @current_company)
      profile = startable_profiles.find { |p| p.id == params.dig(:probation, :employee_profile_id) }
      unless profile
        @profiles = startable_profiles
        flash.now[:alert] = "Choose an employee who isn't already on probation"
        return render :new, status: :unprocessable_entity
      end

      result = Probations::StartService.call(profile: profile, user: current_user,
                                             starts_on: params.dig(:probation, :starts_on))
      if result.success?
        redirect_to admin_probation_path(@current_company.slug, result.value),
                    notice: "Probation started for #{profile.company_membership.display_name}."
      else
        @profiles = startable_profiles
        @selected = profile
        flash.now[:alert] = result.error
        render :new, status: :unprocessable_entity
      end
    end

    def extend_probation
      authorize @probation
      result = Probations::ExtendService.call(probation: @probation, user: current_user,
                                              months: params[:months], reason: params[:reason])
      redirect_after result, -> { "Probation extended to #{@probation.ends_on.strftime('%-d %b %Y')}." }
    end

    def decide
      authorize @probation
      result = Probations::DecideService.call(probation: @probation, user: current_user,
                                              outcome: params[:outcome], note: params[:note],
                                              without_final_review: params[:without_final_review])
      redirect_after result, -> { "Outcome recorded: #{@probation.status_label.downcase}." }
    end

    def cancel
      authorize @probation
      result = Probations::CancelService.call(probation: @probation, user: current_user, reason: params[:reason])
      redirect_after result, -> { "Probation cancelled." }
    end

    private

    def set_probation
      @probation = ProbationPolicy.visible_to(@current_membership)
                     .where(company_id: @current_company.id)
                     .includes(:extensions, :decider, reviews: [:reviewer, :acknowledger],
                               employee_profile: [:team, { company_membership: :user }])
                     .find(params[:id])
    end

    def redirect_after(result, notice)
      target = if params[:return_to] == "profile"
                 admin_employee_profile_path(@current_company.slug, @probation.employee_profile_id, tab: "probation")
               else
                 admin_probation_path(@current_company.slug, @probation)
               end
      if result.success?
        redirect_to target, notice: notice.call
      else
        redirect_to target, alert: result.error
      end
    end

    def filter_by_team(probations)
      case @team_filter
      when nil    then probations
      when "none" then probations.select { |p| p.employee_profile.team_id.nil? }
      else             probations.select { |p| p.employee_profile.team_id == @team_filter }
      end
    end

    # Active team managers by team, for the Reviewer column.
    def managers_by_team
      @current_company.company_memberships.active.team_manager
                      .where.not(team_id: nil).includes(:user).order(:created_at)
                      .group_by(&:team_id).transform_values(&:first)
    end

    # Employees HR can start a probation for: not left, not contractors, not
    # already on one, and never the HR user themselves.
    def startable_profiles
      EmployeeProfile.kept
        .joins(:company_membership)
        .where(company_memberships: { company_id: @current_company.id, status: %w[active pending], deleted_at: nil })
        .where.not(employment_type: "contractor")
        .where.not(id: Probation.open.where(company_id: @current_company.id).select(:employee_profile_id))
        .where.not(id: @current_membership.employee_profile&.id)
        .includes(:team, company_membership: :user)
        .sort_by { |p| p.company_membership.display_name.downcase }
    end

    def probations_csv(probations)
      CSV.generate(headers: true) do |out|
        out << ["Employee", "Job title", "Team", "Reviewer", "Start", "End", "Extended (months)",
                "Status", "Reviews submitted", "Reviews overdue", "Next review due", "Decided on"]
        probations.each do |p|
          profile = p.employee_profile
          next_review = p.open? ? p.next_unfinished_review : nil
          out << [
            profile.company_membership.display_name, profile.job_title, profile.team&.name || "No team",
            helpers.probation_reviewer_name(p, @managers_by_team || managers_by_team),
            p.starts_on.iso8601, p.ends_on.iso8601, p.extended_months, p.status_label,
            "#{p.reviews.count(&:submitted?)} of #{p.reviews.size}", p.overdue_reviews.size,
            next_review&.due_on&.iso8601, p.decided_at&.to_date&.iso8601
          ]
        end
      end
    end
  end
end
