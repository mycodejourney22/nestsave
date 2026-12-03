# Daily: remove candidates whose retention period has ended (see Recruitment::PurgeExpiredCandidatesService).
class PurgeExpiredCandidatesJob < ApplicationJob
  queue_as :scheduler

  def perform
    result = Recruitment::PurgeExpiredCandidatesService.call
    Rails.logger.info("[recruitment] purged #{result.value} expired candidate(s)")
  end
end
