class Interview < ApplicationRecord
  belongs_to :job_application
  belongs_to :interviewer, class_name: "User", optional: true

  MODES = { "in_person" => "In person", "video" => "Video call", "phone" => "Phone call" }.freeze
  RECOMMENDATIONS = {
    "proceed"        => { label: "Proceed",        badge: "bg-primary-50 text-primary-700" },
    "hold"           => { label: "Hold",           badge: "bg-amber-50 text-amber-700" },
    "do_not_proceed" => { label: "Do not proceed", badge: "bg-red-50 text-red-700" }
  }.freeze

  enum :mode,           MODES.keys.index_with(&:itself), prefix: :mode
  enum :recommendation, RECOMMENDATIONS.keys.index_with(&:itself), prefix: :recommend

  validates :scheduled_at, presence: true
  validates :mode, inclusion: { in: MODES.keys }
  validates :score, inclusion: { in: 1..5 }, allow_nil: true
  validates :recommendation, inclusion: { in: RECOMMENDATIONS.keys }, allow_blank: true
  validates :location_or_link, :feedback, length: { maximum: 5_000 }

  scope :upcoming, -> { where("scheduled_at >= ?", Time.current) }

  def mode_label = MODES[mode]
  def recommendation_label = RECOMMENDATIONS.dig(recommendation, :label)
  def recommendation_badge = RECOMMENDATIONS.dig(recommendation, :badge)

  def feedback_given?
    feedback.present? || score.present? || recommendation.present?
  end
end
