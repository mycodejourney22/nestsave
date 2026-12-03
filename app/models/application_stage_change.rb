# Audit trail: every stage move, plus the first "applied" entry (from_stage nil).
class ApplicationStageChange < ApplicationRecord
  belongs_to :job_application
  belongs_to :changer, class_name: "User", foreign_key: :changed_by, optional: true

  validates :to_stage, inclusion: { in: JobApplication::STAGES.keys }

  def initial? = from_stage.nil?
end
