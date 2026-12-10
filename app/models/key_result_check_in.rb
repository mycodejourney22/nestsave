# History of key result check-ins. Never edited or deleted.
class KeyResultCheckIn < ApplicationRecord
  belongs_to :key_result
  belongs_to :company
  belongs_to :membership, class_name: "CompanyMembership"

  validates :confidence, inclusion: { in: KeyResult::CONFIDENCE.keys }

  def readonly?
    persisted?
  end
end
