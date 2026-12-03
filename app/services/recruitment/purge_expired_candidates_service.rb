module Recruitment
  # Soft-deletes candidates (and purges their CVs) whose retention date has
  # passed and who have no active or hired application. Hired candidates are
  # kept because they are linked to an employee profile.
  class PurgeExpiredCandidatesService
    KEEP_STAGES = (JobApplication::ACTIVE_STAGES + ["hired"]).freeze

    def self.call(today: Date.current)
      keep = JobApplication.kept.where(stage: KEEP_STAGES).select(:candidate_id)
      count = 0
      Candidate.kept.where("retain_until < ?", today).where.not(id: keep).find_each do |candidate|
        candidate.erase!
        count += 1
      end
      Result.success(count)
    end
  end
end
