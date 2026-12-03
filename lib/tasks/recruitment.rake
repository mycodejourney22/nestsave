namespace :recruitment do
  desc "Soft-delete candidates (and purge CVs) whose retention period has ended"
  task purge_expired: :environment do
    result = Recruitment::PurgeExpiredCandidatesService.call
    puts "Purged #{result.value} expired candidate(s)."
  end
end
