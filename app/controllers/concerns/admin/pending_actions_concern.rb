module Admin
  module PendingActionsConcern
    extend ActiveSupport::Concern

    def build_pending_actions
      actions = []

      # Leave requests — high priority
      is_team_manager = @current_membership&.team_manager?

      leave_scope = LeaveRequest
        .joins(employee_profile: :company_membership)
        .where(company_memberships: { company_id: @current_company.id })

      leave_scope = if is_team_manager
        leave_scope.where(employee_profiles: { team_id: @current_membership.team_id }).pending
      else
        leave_scope.where(status: %w[pending manager_approved])
      end

      leave_scope
        .includes(:leave_type, employee_profile: { company_membership: :user })
        .order(created_at: :asc)
        .each do |r|
          actions << {
            type:         :leave,
            priority:     :high,
            record:       r,
            name:         r.employee_profile.company_membership.display_name,
            description:  "#{r.leave_type.name} · #{r.total_days} #{"day".pluralize(r.total_days)}",
            sub:          "#{r.start_date.strftime("%-d %b")} – #{r.end_date.strftime("%-d %b %Y")}",
            time:         r.created_at,
            approvable:   true,
            approve_path: is_team_manager ?
                            approve_manager_leave_request_path(@current_company.slug, r) :
                            approve_form_admin_leave_request_path(@current_company.slug, r),
            decline_path: is_team_manager ?
                            decline_manager_leave_request_path(@current_company.slug, r) :
                            decline_form_admin_leave_request_path(@current_company.slug, r)
          }
        end

      # Salary advance requests — high priority
      SalaryAdvance
        .joins(:company_membership)
        .where(company_memberships: { company_id: @current_company.id })
        .pending
        .includes(company_membership: :user)
        .order(applied_at: :asc)
        .each do |a|
          actions << {
            type:         :advance,
            priority:     :high,
            record:       a,
            name:         a.company_membership.display_name,
            description:  "Salary advance · #{gbp_raw(a.amount)}",
            sub:          "#{a.repayment_months} month repayment",
            time:         a.applied_at,
            approvable:   true,
            approve_path: approve_form_admin_salary_advance_path(@current_company.slug, a),
            decline_path: decline_form_admin_salary_advance_path(@current_company.slug, a)
          }
        end

      # Savings plan approvals — high priority
      SavingsPlan
        .joins(:company_membership)
        .where(company_memberships: { company_id: @current_company.id })
        .pending
        .includes(company_membership: :user)
        .order(created_at: :asc)
        .each do |p|
          actions << {
            type:         :savings,
            priority:     :high,
            record:       p,
            name:         p.company_membership.display_name,
            description:  "Savings plan · #{gbp_raw(p.monthly_amount)}/mo",
            sub:          p.name,
            time:         p.created_at,
            approvable:   true,
            approve_path: approve_form_admin_savings_plan_path(@current_company.slug, p),
            decline_path: decline_form_admin_savings_plan_path(@current_company.slug, p)
          }
        end

      # Withdrawal requests — medium priority
      WithdrawalRequest
        .joins(:company_membership)
        .where(company_memberships: { company_id: @current_company.id })
        .pending
        .includes(company_membership: :user, savings_plan: [])
        .order(requested_at: :asc)
        .each do |w|
          actions << {
            type:         :savings,
            priority:     :medium,
            record:       w,
            name:         w.company_membership.display_name,
            description:  "Savings withdrawal · #{gbp_raw(w.amount)}",
            sub:          "From #{w.savings_plan.name}",
            time:         w.requested_at,
            approvable:   true,
            approve_path: approve_form_admin_withdrawal_request_path(@current_company.slug, w),
            decline_path: decline_form_admin_withdrawal_request_path(@current_company.slug, w)
          }
        end

      # Performance reviews awaiting HR sign-off — medium priority, HR only (confidential)
      if @current_membership&.hr_or_above?
        PerformanceReviewPolicy.visible_to(@current_membership)
          .submitted
          .includes(:review_cycle, employee_profile: { company_membership: :user })
          .order(submitted_at: :asc)
          .each do |r|
            actions << {
              type:          :review,
              priority:      :medium,
              record:        r,
              name:          r.employee_profile.company_membership.display_name,
              description:   "Performance review awaiting sign-off",
              sub:           r.review_cycle.name,
              time:          r.submitted_at || r.updated_at,
              approvable:    false,
              action_label:  "Review",
              action_path:   admin_performance_review_path(@current_company.slug, r)
            }
          end
      end

      # OKRs at risk — super admin only
      add_okr_action(actions) if @current_membership&.super_admin?

      # Probations — HR only (confidential): overdue reviews, unread reports, decisions due
      add_probation_actions(actions) if @current_membership&.hr_or_above?

      # Teams with staff but no team manager — HR only
      add_team_manager_action(actions) if @current_membership&.hr_or_above?

      # Monthly check-ins — missed and disputed for super admins, no manager for HR
      add_check_in_actions(actions) if @current_membership&.hr_or_above?

      # New job applications to review — HR only (CVs are personal data)
      if @current_membership&.hr_or_above?
        new_apps = JobApplication.kept.where(company_id: @current_company.id, stage: "new")
        count = new_apps.count
        if count.positive?
          actions << {
            type:          :recruitment,
            priority:      :low,
            record:        nil,
            name:          "#{count} new #{'application'.pluralize(count)} to review",
            description:   "Applications nobody has looked at yet",
            sub:           "Recruitment",
            time:          new_apps.minimum(:created_at),
            approvable:    false,
            action_label:  "Review",
            action_path:   admin_job_openings_path(@current_company.slug)
          }
        end
      end

      # Expiring invites — medium priority
      @current_company.company_memberships
        .kept
        .pending_invites
        .where("invitation_sent_at < ?", 36.hours.ago)
        .order(invitation_sent_at: :asc)
        .each do |m|
          actions << {
            type:         :hr,
            priority:     :medium,
            record:       m,
            name:         m.display_name,
            description:  "Invite pending · No account created yet",
            sub:          "Invited #{(((Time.current - m.invitation_sent_at) / 3600).round)} hours ago",
            time:         m.invitation_sent_at,
            approvable:   false,
            action_label: "Resend",
            action_path:  admin_company_memberships_path(@current_company.slug)
          }
        end

      # Expiring right to work — low priority
      EmployeeProfile
        .joins(:company_membership)
        .where(company_memberships: { company_id: @current_company.id, status: "active" })
        .where("right_to_work_expiry BETWEEN ? AND ?", Date.current, 60.days.from_now)
        .includes(company_membership: :user)
        .order(:right_to_work_expiry)
        .each do |p|
          days_left = (p.right_to_work_expiry - Date.current).to_i
          actions << {
            type:         :hr,
            priority:     :low,
            record:       p,
            name:         p.company_membership.display_name,
            description:  "Right to work expires in #{days_left} #{"day".pluralize(days_left)}",
            sub:          "#{p.right_to_work_status} · Expires #{p.right_to_work_expiry.strftime("%-d %b %Y")}",
            time:         p.right_to_work_expiry.to_time,
            approvable:   false,
            action_label: "View profile",
            action_path:  admin_employee_profile_path(@current_company.slug, p)
          }
        end

      actions.sort_by { |a| [priority_order(a[:priority]), a[:time]] }
    end

    private

    def add_okr_action(actions)
      period = OkrPeriod.default_for(@current_company)
      return unless period&.open?

      krs = KeyResult.kept.where(confidence: %w[at_risk off_track])
                     .where(objective_id: Objective.kept.active.where(company_id: @current_company.id, okr_period_id: period.id).select(:id))
      count = krs.count
      return if count.zero?

      actions << {
        type: :okr, priority: :low, record: nil,
        name: "#{count} key #{'result'.pluralize(count)} at risk or off track this period",
        description: "Objectives & key results", sub: period.name,
        time: krs.maximum(:updated_at), approvable: false,
        action_label: "View", action_path: okrs_root_path(@current_company.slug, period_id: period.id)
      }
    end

    def add_team_manager_action(actions)
      teams = OrgChart::Review.new(@current_company).teams_without_manager.map(&:team)
      return if teams.empty?

      actions << {
        type: :hr, priority: :low, record: nil,
        name: "#{teams.size} #{'team'.pluralize(teams.size)} #{teams.one? ? 'has' : 'have'} no manager",
        description: teams.map(&:name).to_sentence, sub: "Reporting lines",
        time: teams.map(&:updated_at).min, approvable: false,
        action_label: "Check", action_path: admin_reporting_lines_path(@current_company.slug)
      }
    end

    def add_check_in_actions(actions)
      return unless @current_company.check_ins_enabled?
      tracker = check_ins_tracker_path(@current_company.slug)
      action  = { type: :check_in, record: nil, sub: "Monthly check-ins", approvable: false, action_label: "View", action_path: tracker }

      if @current_membership.super_admin?
        visible = CheckInPolicy.visible_to(@current_membership)
        missed  = visible.missed.for_month(Date.current.prev_month)
        if (count = missed.count).positive?
          actions << action.merge(priority: :medium, name: "#{count} #{'check-in'.pluralize(count)} missed last month",
                                  description: "Not logged by the end of the month", time: missed.maximum(:missed_at))
        end
        if (count = visible.disputed.count).positive?
          actions << action.merge(priority: :medium, name: "#{count} #{'check-in'.pluralize(count)} disputed",
                                  description: "The report says it isn't right", time: visible.disputed.minimum(:disputed_at))
        end
      else
        count = CheckIns::ReportingLines.new(@current_company).without_manager_ids.size
        return if count.zero?
        actions << action.merge(priority: :medium, name: "#{count} #{'person'.pluralize(count)} with no manager for check-ins",
                                description: "The company has no owner for them to report to", time: Time.current,
                                action_label: "Check", action_path: admin_reporting_lines_path(@current_company.slug))
      end
    end

    def add_probation_actions(actions)
      today = Date.current
      ProbationPolicy.visible_to(@current_membership)
        .where(status: Probation::OPEN_STATUSES)
        .or(ProbationPolicy.visible_to(@current_membership).where(id: ProbationReview.unread.select(:probation_id)))
        .includes(:reviews, employee_profile: { company_membership: :user })
        .each do |probation|
          name = probation.employee_profile.company_membership.display_name
          path = admin_probation_path(@current_company.slug, probation)

          probation.overdue_reviews(today).each do |review|
            actions << {
              type: :probation, priority: :high, record: review, name: name,
              description: "Probation review overdue · #{review.title}",
              sub: "Due #{review.due_on.strftime('%-d %b')} · #{review.days_overdue(today)} #{'day'.pluralize(review.days_overdue(today))} overdue",
              time: review.due_on.to_time, approvable: false, action_label: "View", action_path: path
            }
          end

          probation.unread_reviews.each do |review|
            actions << {
              type: :probation, priority: :medium, record: review, name: name,
              description: "Probation review to read · #{review.title}",
              sub: [review.progress_label, review.final? ? review.recommendation_label : nil].compact.join(" · "),
              time: review.submitted_at || review.updated_at, approvable: false, action_label: "Read",
              action_path: admin_probation_review_path(@current_company.slug, review)
            }
          end

          next unless probation.decision_due?(today)
          overdue = probation.decision_overdue?(today)
          actions << {
            type: :probation, priority: overdue ? :high : :medium, record: probation, name: name,
            description: overdue ? "Probation ended with no decision" : "Probation decision due",
            sub: "#{overdue ? 'Ended' : 'Ends'} #{probation.ends_on.strftime('%-d %b %Y')}",
            time: probation.ends_on.to_time, approvable: false, action_label: "Decide", action_path: path
          }
        end
    end

    def priority_order(p)
      { high: 0, medium: 1, low: 2 }[p] || 3
    end

    def gbp_raw(amount)
      symbol = @current_company&.currency_symbol.presence || "£"
      ActionController::Base.helpers.number_to_currency(amount || 0, unit: symbol, precision: 2, delimiter: ",")
    end
  end
end
