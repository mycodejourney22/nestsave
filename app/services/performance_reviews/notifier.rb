module PerformanceReviews
  # Sends review notifications (in-app + email). Recipients are only ever
  # HR admins and team managers: the reviewed employee is never notified.
  module Notifier
    module_function

    def hr_memberships(company, except_user_ids: [])
      company.company_memberships.active
             .where(role: %w[hr_admin super_admin])
             .where.not(user_id: nil)
             .where.not(user_id: except_user_ids.compact)
             .includes(:user)
    end

    def team_manager_for(review)
      team_id = review.employee_profile.team_id
      return nil unless team_id
      review.company.company_memberships.active.team_manager
            .where(team_id: team_id).where.not(user_id: nil).includes(:user).first
    end

    # Who is expected to write the review.
    def reviewers_for(review, except_user_ids: [])
      if review.reviewer_role == :team_manager
        [team_manager_for(review)].compact.map(&:user)
      else
        hr_memberships(review.company,
                       except_user_ids: except_user_ids + [review.employee_profile.user&.id]).map(&:user)
      end
    end

    def deliver(user:, company:, title:, body:, link:, event:)
      return unless user
      NotificationService.create(user: user, company: company, title: title, body: body,
                                 link: link, category: "performance", event: event)
    end

    def manager_link(company)  = "/#{company.slug}/manager/performance_reviews"
    def cycle_link(review)     = "/#{review.company.slug}/admin/review_cycles/#{review.review_cycle_id}"
    def review_link(review)    = "/#{review.company.slug}/admin/performance_reviews/#{review.id}"

    def edit_link(review)
      if review.reviewer_role == :team_manager
        "/#{review.company.slug}/manager/performance_reviews/#{review.id}/edit"
      else
        "/#{review.company.slug}/admin/performance_reviews/#{review.id}/edit"
      end
    end
  end
end
