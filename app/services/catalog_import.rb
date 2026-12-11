# Saves summarized device data into the metrics a user tracks (Settings >
# Devices). Device-independent: a connector passes the measurement type, its
# own source name and per-day (or per-recording) values keyed by catalog key.
#
# Only catalog metrics the user tracks are saved. Each value is upserted by
# (source, external_id), so importing the same day again updates it.
class CatalogImport
  Summary = Struct.new(:saved, :days, :untracked_keys, keyword_init: true)

  # Daily summaries are stamped at noon UTC so the entry stays on its calendar
  # day whatever time zone it is displayed in.
  DAILY_TIME = 12

  def initialize(duser:, measurement_type_key:, source:)
    @duser = duser
    @type = MeasurementType.find_by!(key: measurement_type_key)
    @source = source
  end

  # Tracked metrics for this measurement type, keyed by catalog key.
  def tracked_metrics
    @tracked_metrics ||= Metric.joins(:catalog_metric)
                               .where(duser_id: @duser.id, catalog_metrics: { measurement_type_id: @type.id })
                               .includes(:catalog_metric)
                               .index_by { |m| m.catalog_metric.key }
  end

  # days: objects with #date, #metrics ({ catalog_key => value }) and
  # #skipped?. Skipped days are never saved.
  def save_days(days)
    saved = 0
    saved_days = 0
    DuserMetric.transaction do
      days.reject(&:skipped?).each do |day|
        count = 0
        tracked_metrics.each do |key, metric|
          value = day.metrics[key]
          next if value.nil?
          DuserMetric.upsert_from_source!(
            duser: @duser, metric: metric, source: @source, external_id: day.date.iso8601,
            value: value, occur_dttm: Time.utc(day.date.year, day.date.month, day.date.day, DAILY_TIME)
          )
          count += 1
        end
        saved += count
        saved_days += 1 if count.positive?
      end
    end
    untracked = @type.catalog_metrics.pluck(:key) - tracked_metrics.keys
    Summary.new(saved: saved, days: saved_days, untracked_keys: untracked)
  end
end
