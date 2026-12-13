module PerformanceReviews
  # Opens a cycle and creates a not_started review for every active employee
  # who has a reviewer:
  #   - `employee` role: their team's manager (skipped if the team has none)
  #   - managers / HR / super admins: HR (skipped if no other HR exists)
  # Safe to call again: existing reviews are left untouched.
  # Also opens everyone's self-assessment (SelfAssessments::OpenService).
  class OpenCycleService
    def self.call(cycle:, user:)
      new(cycle, user).call
    end

    def initialize(cycle, user)
      @cycle   = cycle
      @user    = user
      @company = cycle.company
    end

    def call
      return Result.failure("This cycle is closed") if @cycle.closed?

      was_draft = @cycle.draft?
      created   = 0

      ActiveRecord::Base.transaction do
        managed_team_ids = @company.company_memberships.active.team_manager
                                   .where.not(team_id: nil).where.not(user_id: nil)
                                   .pluck(:team_id).to_set
        hr_user_ids = Notifier.hr_memberships(@company).pluck(:user_id)

        eligible_profiles.find_each do |profile|
          membership = profile.company_membership
          if PerformanceReview::HR_REVIEWED_ROLES.include?(membership.role)
            next if (hr_user_ids - [membership.user_id]).empty?
          else
            next unless profile.team_id && managed_team_ids.include?(profile.team_id)
          end

          review = @cycle.performance_reviews.find_or_create_by!(employee_profile_id: profile.id) do |r|
            r.company_id = @company.id
            r.status     = "not_started"
          end
          created += 1 if review.previously_new_record?
        end

        @cycle.update!(status: :open) if was_draft

        # Every active employee also gets their own self-assessment.
        @self_assessments = SelfAssessments::OpenService.new(@cycle)
        @new_self_assessments = @self_assessments.create_missing!
      end

      notify_reviewers if was_draft
      @self_assessments.notify(@new_self_assessments)
      Result.success(created)
    rescue => e
      Result.failure(e.message)
    end

    private

    def eligible_profiles
      EmployeeProfile.kept
        .joins(:company_membership)
        .where(company_memberships: { company_id: @company.id, status: "active", deleted_at: nil })
        .includes(:company_membership)
    end

    def notify_reviewers
      due     = @cycle.manager_due_on.strftime("%-d %b %Y")
      reviews = @cycle.performance_reviews.pending.includes(employee_profile: :company_membership)

      # Team managers: one message each with their count.
      team_counts = reviews.select { |r| r.reviewer_role == :team_manager }
                           .group_by { |r| r.employee_profile.team_id }
      team_counts.each do |team_id, list|
        manager = @company.company_memberships.active.team_manager
                          .where(team_id: team_id).where.not(user_id: nil).includes(:user).first
        next unless manager
        send_opened(manager.user, list.size, due, Notifier.manager_link(@company))
      end

      # HR: reviews of managers / HR, excluding each HR user's own review.
      hr_reviews = reviews.select { |r| r.reviewer_role == :hr }
      return if hr_reviews.empty?
      Notifier.hr_memberships(@company).each do |m|
        count = hr_reviews.count { |r| r.employee_profile.company_membership.user_id != m.user_id }
        next if count.zero?
        send_opened(m.user, count, due, "/#{@company.slug}/admin/review_cycles/#{@cycle.id}")
      end
    end

    def send_opened(user, count, due, link)
      body = "You have #{count} #{'review'.pluralize(count)} to complete by #{due}"
      Notifier.deliver(user: user, company: @company, title: "#{@cycle.name} reviews are open",
                       body: body, link: link, event: "review_cycle_opened")
      PerformanceReviewMailer.cycle_opened(user, @cycle, count, link).deliver_later
    end
  end
end
