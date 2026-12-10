# A measurable result for an objective. Progress runs from start to target and
# works for "reduce" targets too (target below start). Milestones are done or not.
class KeyResult < ApplicationRecord
  METRIC_TYPES = {
    "number"     => "Number",
    "percentage" => "Percentage",
    "currency"   => "Currency",
    "milestone"  => "Milestone (done / not done)"
  }.freeze
  CONFIDENCE = {
    "on_track"  => { label: "On track",  dot: "bg-primary-500", bar: "bg-primary-500", text: "text-primary-700" },
    "at_risk"   => { label: "At risk",   dot: "bg-amber-500",   bar: "bg-amber-500",   text: "text-amber-700" },
    "off_track" => { label: "Off track", dot: "bg-red-500",     bar: "bg-red-500",     text: "text-red-700" }
  }.freeze

  belongs_to :objective, inverse_of: :key_results
  belongs_to :company
  has_many :check_ins, -> { order(created_at: :desc) }, class_name: "KeyResultCheckIn", dependent: :delete_all

  enum :metric_type, METRIC_TYPES.keys.index_with(&:itself), prefix: :metric
  enum :confidence,  CONFIDENCE.keys.index_with(&:itself)

  validates :title, presence: true, length: { maximum: 140 }
  validates :metric_type, inclusion: { in: METRIC_TYPES.keys }
  validates :confidence, inclusion: { in: CONFIDENCE.keys }
  validates :unit, length: { maximum: 20 }
  validates :start_value, :target_value, presence: true, unless: :metric_milestone?
  validate  :target_differs_from_start

  before_validation :default_current_value
  before_save :set_progress

  # Percentage of the way from start to target, clamped to 0..100.
  def self.progress_between(start, target, current)
    return 0.to_d if start.nil? || target.nil? || current.nil? || start == target
    raw = (current.to_d - start.to_d) / (target.to_d - start.to_d) * 100
    raw.clamp(0, 100).round(2)
  end

  def calculated_progress
    metric_milestone? ? (completed? ? 100.to_d : 0.to_d) : self.class.progress_between(start_value, target_value, current_value)
  end

  def confidence_label = CONFIDENCE.dig(confidence, :label)
  def confidence_meta  = CONFIDENCE[confidence]

  # "38 → 60, now 49" / "milestone, done"
  def summary
    return "milestone, #{completed? ? 'done' : 'not done'}" if metric_milestone?
    "#{format_value(start_value)} → #{format_value(target_value)}, now #{format_value(current_value)}"
  end

  def format_value(value)
    return "—" if value.nil?
    number = value.to_d == value.to_d.truncate ? value.to_i.to_s : value.to_d.round(2).to_s("F")
    case metric_type
    when "percentage" then "#{number}%"
    when "currency"   then "#{unit}#{number}"
    else unit.present? ? "#{number} #{unit}" : number
    end
  end

  private

  def default_current_value
    self.current_value = start_value if current_value.nil? && !metric_milestone?
  end

  def set_progress
    self.progress = calculated_progress
  end

  def target_differs_from_start
    return if metric_milestone? || start_value.nil? || target_value.nil?
    errors.add(:target_value, "must be different from the start value") if start_value == target_value
  end
end
