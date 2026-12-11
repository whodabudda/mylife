class DuserMetric < ActiveRecord::Base
  belongs_to :duser
  #belongs_to :unit
  belongs_to :metric
  scope :for_duser, ->(pduser_id) { where("duser_metrics.duser_id = ?",pduser_id) }
  scope :for_series, ->(pmetric_id) { where("duser_metrics.metric_id in (?)",pmetric_id) }
  # Decimals allowed (story 1.3); zero is allowed because device data has real
  # zeros (0 % time below range, 0 PVCs). Negative values are not.
  validates :value, presence: true, numericality: { greater_than_or_equal_to: 0 }

  # Where an entry came from (story 1.4). Web form and table entries are
  # "manual"; imports set their own source and the provider's key in
  # external_id (a record id, or the date for a daily summary). Neither is
  # ever taken from request params.
  SOURCES = %w(manual fitbit oura apple_health assistant dexcom kardia).freeze
  validates :source, inclusion: { in: SOURCES }

  # Inserts or updates the entry for (duser, metric, source, external_id), so
  # re-syncing the same record or day never creates a duplicate. Returns it.
  def self.upsert_from_source!(duser:, metric:, source:, external_id:, value:, occur_dttm:)
    raise ArgumentError, "external_id is required" if external_id.blank?
    attempts = 0
    begin
      entry = find_or_initialize_by(duser_id: duser.is_a?(Integer) ? duser : duser.id,
                                    metric_id: metric.is_a?(Integer) ? metric : metric.id,
                                    source: source, external_id: external_id.to_s)
      entry.update!(value: value, occur_dttm: occur_dttm)
      entry
    rescue ActiveRecord::RecordNotUnique
      # Another sync inserted the same key between our lookup and insert.
      attempts += 1
      retry if attempts < 2
      raise
    end
  end

  # A copy of an entry (the "+" clone button) is always a new manual entry.
  def dup_as_manual
    dup.tap { |copy| copy.source = "manual"; copy.external_id = nil }
  end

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
