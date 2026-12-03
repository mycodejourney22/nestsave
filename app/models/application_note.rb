# Internal note on an application, visible to HR and the hiring team's manager.
class ApplicationNote < ApplicationRecord
  belongs_to :job_application
  belongs_to :author, class_name: "User", optional: true

  validates :body, presence: true, length: { maximum: 5_000 }
end
