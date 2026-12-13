module SelfAssessments
  # Creates a not_started self-assessment for every active employee profile in
  # the cycle's company and tells each new one it's open. Safe to call again:
  # existing self-assessments are left alone and nobody is notified twice.
  #
  # Called from PerformanceReviews::OpenCycleService: `create_missing!` inside its
  # transaction, then `notify` once it has committed. HR can also run it on a
  # cycle that's already open (SelfAssessments::OpenForCycleService), e.g. one
  # opened before self-assessments existed, or for staff who joined since.
  class OpenService
    def self.call(cycle:)
      new(cycle).call
    end

    def initialize(cycle)
      @cycle   = cycle
      @company = cycle.company
    end

    def call
      return Result.failure("This cycle isn't open") unless @cycle.open?
      created = ActiveRecord::Base.transaction { create_missing! }
      notify(created)
      Result.success(created.size)
    rescue => e
      Result.failure(e.message)
    end

    # Active staff who don't have a self-assessment in this cycle yet.
    def missing_profiles
      existing = SelfAssessment.where(review_cycle_id: @cycle.id).pluck(:employee_profile_id).to_set
      eligible_profiles.reject { |p| existing.include?(p.id) }
    end

    # Returns the self-assessments it created.
    def create_missing!
      missing_profiles.map do |profile|
        @cycle.self_assessments.create!(company_id: @company.id, employee_profile_id: profile.id,
                                        status: "not_started")
      end
    end

    def notify(self_assessments)
      due = Notifier.date(@cycle.self_assessment_due_on)
      self_assessments.each do |sa|
        user = sa.employee_profile.user
        next unless user
        Notifier.deliver(user: user, company: @company,
                         title: "Your #{@cycle.name} self-assessment is open",
                         body:  "Your #{@cycle.name} self-assessment is open. Please complete it by #{due}.",
                         link:  Notifier.employee_link(sa), event: "self_assessment_opened")
        SelfAssessmentMailer.opened(user, sa).deliver_later
      end
    end

    private

    def eligible_profiles
      EmployeeProfile.kept
        .joins(:company_membership)
        .where(company_memberships: { company_id: @company.id, status: "active", deleted_at: nil })
        .includes(company_membership: :user)
        .to_a
    end
  end
end
