class DuserMetric < ActiveRecord::Base
  belongs_to :duser
  #belongs_to :unit
  belongs_to :metric
  scope :for_duser, ->(pduser_id) { where("duser_metrics.duser_id = ?",pduser_id) }
  scope :for_series, ->(pmetric_id) { where("duser_metrics.metric_id in (?)",pmetric_id) }
  # Decimals allowed (story 1.3); zero is allowed because device data has real
  # zeros (0 % time below range, 0 PVCs). Negative values are not.
  validates :value, presence: true, numericality: { greater_than_or_equal_to: 0 }

  # The column is decimal(10,3), which Rails reads as BigDecimal. BigDecimal
  # serializes to JSON as a string ("182.4") and isn't a plain number for the
  # charts or Rserve, so every read goes through normalize_value: whole numbers
  # stay Integers (existing data behaves exactly as before), fractions become
  # Floats. Code that bypasses the reader (pluck, raw SQL) must call it too.
  def self.normalize_value(v)
    return v if v.nil?
    n = v.is_a?(String) ? BigDecimal(v) : v
    n == n.to_i ? n.to_i : n.to_f
  rescue ArgumentError
    v
  end

  def value
    self.class.normalize_value(super)
  end

  def unit_name
  	Rails.logger.info "In unit_name"
    Unit.find(self.metric.unit_id).name
  end
end
