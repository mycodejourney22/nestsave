module Probations
  # Works out who writes a probation's reviews and sends probation
  # notifications (in-app + email). Recipients are only ever HR admins, super
  # admins and team managers: the employee on probation is never notified.
  module Notifier
    module_function

    # Roles whose probation reviews HR writes instead of a team manager.
    HR_REVIEWED_ROLES = PerformanceReview::HR_REVIEWED_ROLES

    def hr_memberships(company, except_user_ids: [])
      company.company_memberships.active
             .where(role: %w[hr_admin super_admin])
             .where.not(user_id: nil)
             .where.not(user_id: except_user_ids.compact)
             .includes(:user)
    end

    # The active team manager who reviews this employee, or nil when HR does:
    # no team, no active manager, or the employee is a manager or HR themselves.
    # Worked out at the time of asking, so a team or role change is picked up.
    def team_manager_for(profile)
      membership = profile.company_membership
      return nil if membership.nil? || HR_REVIEWED_ROLES.include?(membership.role)
      return nil if profile.team_id.nil?

      membership.company.company_memberships.active.team_manager
                .where(team_id: profile.team_id)
                .where.not(user_id: [nil, membership.user_id])
                .includes(:user).order(:created_at).first
    end

    def reviewer_role(probation_or_review)
      team_manager_for(probation_or_review.employee_profile) ? :team_manager : :hr
    end

    # Users expected to write the reviews. HR when there's no team manager.
    def reviewers_for(probation_or_review, except_user_ids: [])
      profile = probation_or_review.employee_profile
      manager = team_manager_for(profile)
      users = if manager
                [manager.user]
              else
                hr_memberships(profile.company_membership.company, except_user_ids: except_user_ids).map(&:user)
              end
      without_employee(users, profile).reject { |u| except_user_ids.include?(u.id) }
    end

    def hr_users_for(probation_or_review, except_user_ids: [])
      profile = probation_or_review.employee_profile
      without_employee(hr_memberships(profile.company_membership.company, except_user_ids: except_user_ids).map(&:user), profile)
    end

    # Never notify the employee on probation, even if the data is odd.
    def without_employee(users, profile)
      employee_user_id = profile.company_membership&.user_id
      users.compact.uniq(&:id).reject { |u| u.id == employee_user_id }
    end

    # In-app notification plus email for each recipient.
    def deliver_all(users:, company:, title:, body:, link:, event:)
      users.each do |user|
        NotificationService.create(user: user, company: company, title: title, body: body,
                                   link: link, category: "probation", event: event)
        ProbationMailer.notice(user, company, title, body, link).deliver_later
      end
      users.size
    end

    def date(value) = value.strftime("%-d %b %Y")

    def admin_probation_link(probation)
      "/#{probation.company.slug}/admin/probations/#{probation.id}"
    end

    def admin_review_link(review)
      "/#{review.company.slug}/admin/probation_reviews/#{review.id}"
    end

    def manager_index_link(company)
      "/#{company.slug}/manager/probation_reviews"
    end

    # Where the reviewer goes to write the review.
    def edit_link(review)
      if reviewer_role(review) == :team_manager
        "/#{review.company.slug}/manager/probation_reviews/#{review.id}/edit"
      else
        "/#{review.company.slug}/admin/probation_reviews/#{review.id}/edit"
      end
    end
  end
end
