# A studio (team) an opening is hiring for. Unused when the opening is for all studios.
class JobOpeningTeam < ApplicationRecord
  belongs_to :job_opening
  belongs_to :team
end
