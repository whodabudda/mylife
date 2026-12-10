require "test_helper"

class GlucoseDailySummaryTest < ActiveSupport::TestCase
  Reading = Glucose::DailySummary::Reading

  # One reading every 5 minutes for `count` slots of a UTC day.
  def day_of(date, values)
    start = Time.utc(date.year, date.month, date.day)
    values.each_with_index.map { |v, i| Reading.new(date: date, at: start + i * 5.minutes, mgdl: v) }
  end

  test "summarizes a full day with consensus metrics" do
    date = Date.new(2026, 3, 1)
    # 288 readings: 144 at 100, 72 at 200, 36 at 60, 36 at 50
    values = [100] * 144 + [200] * 72 + [60] * 36 + [50] * 36
    day = Glucose::DailySummary.new(day_of(date, values)).days.first

    refute day.skipped?
    m = day.metrics
    assert_equal 288, day.reading_count
    assert_in_delta 113.75, m["mean_mgdl"], 0.06       # (14400+14400+2160+1800)/288
    assert_in_delta 3.31 + 0.02392 * 113.75, m["gmi_pct"], 0.06
    assert_equal 50.0, m["tir_pct"]                     # 144/288 at 100
    assert_equal 25.0, m["tbr_70_pct"]                  # 60s and 50s
    assert_equal 12.5, m["tbr_54_pct"]                  # 50s only
    assert_equal 25.0, m["tar_180_pct"]
    assert_equal 0.0, m["tar_250_pct"]
    assert_equal 100.0, m["wear_pct"]
    assert m["cv_pct"] > 0
  end

  test "range limits are inclusive at 70 and 180" do
    date = Date.new(2026, 3, 2)
    day = Glucose::DailySummary.new(day_of(date, [70, 180] * 144)).days.first
    assert_equal 100.0, day.metrics["tir_pct"]
    assert_equal 0.0, day.metrics["tbr_70_pct"]
    assert_equal 0.0, day.metrics["tar_180_pct"]
  end

  test "skips a day with less than 70 percent wear" do
    date = Date.new(2026, 3, 3)
    day = Glucose::DailySummary.new(day_of(date, [120] * 150)).days.first   # 52%
    assert day.skipped?
    assert_match(/52%/, day.skipped_reason)
    assert_equal ["wear_pct"], day.metrics.keys
  end

  test "counts each 5-minute slot once for wear" do
    date = Date.new(2026, 3, 4)
    readings = day_of(date, [120] * 288)
    duplicates = readings.map { |r| Reading.new(date: r.date, at: r.at + 1.minute, mgdl: r.mgdl) }
    day = Glucose::DailySummary.new(readings + duplicates).days.first
    assert_equal 100.0, day.metrics["wear_pct"]
  end

  test "ignores readings without a value and orders days" do
    a = day_of(Date.new(2026, 3, 6), [120] * 288)
    b = day_of(Date.new(2026, 3, 5), [120] * 288) + [Reading.new(date: Date.new(2026, 3, 5), at: Time.utc(2026, 3, 5), mgdl: nil)]
    days = Glucose::DailySummary.new(a + b).days
    assert_equal [Date.new(2026, 3, 5), Date.new(2026, 3, 6)], days.map(&:date)
    assert_equal 288, days.first.reading_count
  end

  test "converts mmol/L to mg/dL" do
    assert_equal 180, Glucose::DailySummary.mgdl_from_mmol(10.0)
  end
end
