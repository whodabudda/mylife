module Glucose
  # Summarizes CGM readings per local day into the "glucose" catalog metrics
  # (db/seeds/catalog/glucose.rb), following the international consensus on
  # time in range. Device-independent: a connector supplies Reading objects.
  #
  # Days with less than MIN_WEAR of the day covered are reported as skipped,
  # not summarized, so a partial day never produces a misleading number.
  class DailySummary
    # date: the local calendar day of the reading (as the device showed it),
    # at: the reading time (UTC), mgdl: glucose in mg/dL.
    Reading = Struct.new(:date, :at, :mgdl, keyword_init: true)
    Day = Struct.new(:date, :reading_count, :metrics, :skipped_reason, keyword_init: true) do
      def skipped? = skipped_reason.present?
    end

    SLOT = 5.minutes
    SLOTS_PER_DAY = (1.day / SLOT).to_i   # 288
    MIN_WEAR = 70.0                       # percent

    MMOL_TO_MGDL = 18.0156

    def self.mgdl_from_mmol(mmol)
      (mmol.to_f * MMOL_TO_MGDL).round
    end

    def initialize(readings)
      @readings = readings.reject { |r| r.mgdl.nil? }
    end

    # Days in date order.
    def days
      @readings.group_by(&:date).sort.map { |date, readings| summarize(date, readings) }
    end

    private

    def summarize(date, readings)
      # Count each 5-minute slot once (1-minute devices, duplicates, backfill).
      slots = readings.map { |r| r.at.to_i / SLOT.to_i }.uniq.size
      wear = (100.0 * slots / SLOTS_PER_DAY).clamp(0, 100)
      if wear < MIN_WEAR
        return Day.new(date: date, reading_count: readings.size, metrics: { "wear_pct" => wear.round(1) },
                       skipped_reason: "only #{wear.round}% of the day has readings (needs #{MIN_WEAR.round}%)")
      end

      values = readings.map { |r| r.mgdl.to_f }
      n = values.size
      mean = values.sum / n
      sd = n > 1 ? Math.sqrt(values.sum { |v| (v - mean)**2 } / (n - 1)) : 0.0
      pct = ->(&cond) { (100.0 * values.count(&cond) / n).round(1) }

      metrics = {
        "mean_mgdl"   => mean.round(1),
        "gmi_pct"     => (3.31 + 0.02392 * mean).round(1),
        "cv_pct"      => (100.0 * sd / mean).round(1),
        "tir_pct"     => pct.call { |v| v >= 70 && v <= 180 },
        "tbr_70_pct"  => pct.call { |v| v < 70 },
        "tbr_54_pct"  => pct.call { |v| v < 54 },
        "tar_180_pct" => pct.call { |v| v > 180 },
        "tar_250_pct" => pct.call { |v| v > 250 },
        "wear_pct"    => wear.round(1),
      }
      Day.new(date: date, reading_count: n, metrics: metrics, skipped_reason: nil)
    end
  end
end
