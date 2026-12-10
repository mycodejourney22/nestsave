# History of probation extensions. Never edited or deleted.
class ProbationExtension < ApplicationRecord
  belongs_to :probation
  belongs_to :company
  belongs_to :extender, class_name: "User", foreign_key: :extended_by, optional: true

  validates :months, inclusion: { in: Probation::EXTENSION_OPTIONS }
  validates :reason, :previous_ends_on, :new_ends_on, presence: true

  def readonly?
    persisted?
  end
end
