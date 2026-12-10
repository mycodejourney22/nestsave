module Okrs
  # Draft -> active. Needs 1 to 5 key results. A company objective is announced
  # to every HR admin and team manager; an individual one to the super admin(s).
  class ActivateObjectiveService
    def self.call(objective:, user:)
      new(objective, user).call
    end

    def initialize(objective, user)
      @objective = objective
      @user      = user
    end

    def call
      return Result.failure("You can't activate this objective") unless ObjectivePolicy.new(@user, @objective).activate?
      count = @objective.key_results.reload.size
      if count.zero?
        return Result.failure("Add at least 1 key result to activate")
      elsif count > Objective::MAX_KEY_RESULTS
        return Result.failure("An objective can have at most #{Objective::MAX_KEY_RESULTS} key results")
      end

      ActiveRecord::Base.transaction { @objective.update!(status: "active") }
      notify
      Result.success(@objective)
    rescue => e
      Result.failure(e.message)
    end

    private

    def notify
      company = @objective.company
      link    = Notifier.objective_link(@objective)
      if @objective.company?
        Notifier.deliver(Notifier.hr_and_managers(company, except_user_ids: [@user.id]), company: company,
                         title: "New company objective for #{@objective.okr_period.name}: #{@objective.title}",
                         link: link, event: "okr_company_objective_activated")
      else
        Notifier.deliver(Notifier.super_admins(company, except_user_ids: [@user.id]), company: company,
                         title: "#{@objective.owner_name} set an objective: #{@objective.title}",
                         link: link, event: "okr_individual_objective_activated")
      end
    end
  end
end
