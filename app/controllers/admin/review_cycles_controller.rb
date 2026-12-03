require "csv"

module Admin
  # Confidential: HR only.
  class ReviewCyclesController < ApplicationController
    before_action :require_hr!
    before_action :set_cycle, only: [:show, :open, :close, :export]

    def index
      authorize ReviewCycle.new(company: @current_company)
      latest = cycles.where.not(status: "draft").recent_first.first || cycles.recent_first.first
      redirect_to admin_review_cycle_path(@current_company.slug, latest) if latest
    end

    def show
      authorize @cycle
      @cycles   = cycles.recent_first
      all       = cycle_reviews
      @stats    = build_stats(all)
      @rec_counts   = all.completed.where.not(recommendation: nil).group(:recommendation).count
      @hiring_needs = @cycle.hiring_needs.includes(:team).order(:created_at)
      @teams        = @current_company.teams.active.order(:name)
      @managers_by_team = @current_company.company_memberships.active.team_manager
                                          .where.not(team_id: nil).includes(:user).index_by(&:team_id)

      @team_filter   = params[:team_id].presence
      @status_filter = params[:status].presence_in(PerformanceReview::STATUSES)
      @reviews = all
      @reviews = @reviews.where(employee_profiles: { team_id: @team_filter }) if @team_filter
      @reviews = @reviews.where(status: @status_filter) if @status_filter
      @reviews = @reviews.sort_by { |r| r.full_name.to_s.downcase }
    end

    def new
      year   = Date.current.year
      @cycle = ReviewCycle.new(company: @current_company, name: "#{year} Year-end",
                               period_start: Date.new(year, 1, 1), period_end: Date.new(year, 12, 31),
                               manager_due_on: Date.current + 3.weeks)
      authorize @cycle
    end

    def create
      @cycle = ReviewCycle.new(cycle_params.merge(company: @current_company, created_by: current_user.id, status: :draft))
      authorize @cycle
      if @cycle.save
        redirect_to admin_review_cycle_path(@current_company.slug, @cycle),
                    notice: "Review cycle created. Open it when you're ready for managers to start."
      else
        render :new, status: :unprocessable_entity
      end
    end

    def open
      authorize @cycle
      result = PerformanceReviews::OpenCycleService.call(cycle: @cycle, user: current_user)
      if result.success?
        redirect_to admin_review_cycle_path(@current_company.slug, @cycle),
                    notice: "Cycle opened. #{result.value} #{'review'.pluralize(result.value)} created and reviewers notified."
      else
        redirect_to admin_review_cycle_path(@current_company.slug, @cycle), alert: result.error
      end
    end

    def close
      authorize @cycle
      result = PerformanceReviews::CloseCycleService.call(cycle: @cycle, user: current_user)
      if result.success?
        redirect_to admin_review_cycle_path(@current_company.slug, @cycle), notice: "Cycle closed."
      else
        redirect_to admin_review_cycle_path(@current_company.slug, @cycle), alert: result.error
      end
    end

    def export
      authorize @cycle
      reviews = cycle_reviews.includes(:scores).sort_by { |r| r.full_name.to_s.downcase }
      csv = CSV.generate(headers: true) do |out|
        out << ["Employee", "Job title", "Team", "Reviewer", "Status", "Overall score",
                *PerformanceReview::CRITERIA.map { |c| c[:label] },
                "Recommendation", "Training needed", "Strengths", "Weaknesses", "Justification",
                "Submitted at", "Signed off at", "Follow-up"]
        reviews.each do |r|
          scores = r.scores_by_criterion
          out << [r.full_name, r.employee_profile.job_title, r.employee_profile.team&.name,
                  r.reviewer&.full_name, r.status_label, r.overall_score&.to_f,
                  *PerformanceReview::CRITERION_KEYS.map { |k| scores[k] },
                  r.recommendation_label, r.training_needed, r.strengths, r.weaknesses, r.justification,
                  r.submitted_at&.to_date, r.signed_off_at&.to_date, r.follow_up]
        end
      end
      send_data csv, filename: "#{@cycle.name.parameterize}-reviews.csv", type: "text/csv"
    end

    private

    def cycles
      ReviewCycle.kept.where(company_id: @current_company.id)
    end

    def set_cycle
      @cycle = cycles.find(params[:id])
    end

    def cycle_reviews
      PerformanceReviewPolicy.visible_to(@current_membership)
        .where(review_cycle_id: @cycle.id)
        .joins(:employee_profile)
        .includes(:reviewer, employee_profile: [:team, { company_membership: :user }])
    end

    def build_stats(reviews)
      total     = reviews.count
      completed = reviews.completed.count
      avg       = reviews.completed.average(:overall_score)&.round(1)
      prev      = @cycle.previous_closed_cycle
      prev_avg  = prev && PerformanceReviewPolicy.visible_to(@current_membership)
                            .where(review_cycle_id: prev.id).completed.average(:overall_score)&.round(1)
      {
        total:       total,
        completed:   completed,
        percent:     total.zero? ? 0 : (completed * 100.0 / total).round,
        average:     avg,
        prev_cycle:  prev,
        delta:       (avg && prev_avg) ? (avg - prev_avg).round(1) : nil,
        outstanding: reviews.pending.count,
        awaiting:    reviews.submitted.count
      }
    end

    def cycle_params
      params.require(:review_cycle).permit(:name, :period_start, :period_end, :manager_due_on)
    end
  end
end
