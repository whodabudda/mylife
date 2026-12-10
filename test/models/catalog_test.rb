require "test_helper"
require "rake"

# The measurement catalog: seeds load, rerun safely, and devices get their
# metrics through measurement types.
class CatalogTest < ActiveSupport::TestCase
  setup do
    TestSupport.system_duser
    Rails.application.load_tasks unless Rake::Task.task_defined?("catalog:seed")
    seed!
  end

  def seed!
    Rake::Task["catalog:seed"].reenable
    capture_io { Rake::Task["catalog:seed"].invoke }
  end

  test "seeds ecg and glucose measurement types with their metrics" do
    assert_equal "per_recording", MeasurementType.find_by!(key: "ecg").aggregation
    assert_equal "daily", MeasurementType.find_by!(key: "glucose").aggregation
    assert_equal 12, MeasurementType.find_by!(key: "ecg").catalog_metrics.count
    assert_equal 9, MeasurementType.find_by!(key: "glucose").catalog_metrics.count
  end

  test "rerunning the seed changes nothing" do
    counts = [MeasurementType, CatalogMetric, Device, DeviceMeasurementType, Unit].map(&:count)
    seed!
    assert_equal counts, [MeasurementType, CatalogMetric, Device, DeviceMeasurementType, Unit].map(&:count)
  end

  test "reuses an existing system unit instead of creating a duplicate" do
    assert_equal 1, Unit.where(name: "Milligrams per Deciliter", duser_id: Duser.system_user).count
    assert_equal 1, Unit.where(name: "Milliseconds", duser_id: Duser.system_user).count
  end

  test "a device gets the catalog metrics of the measurement types it supplies" do
    kardia = Device.find_by!(key: "kardia_6l")
    assert_equal %w(ecg), kardia.measurement_types.pluck(:key)
    assert_includes kardia.catalog_metrics.map(&:full_key), "ecg.qrs_ms"
    assert_not_includes kardia.catalog_metrics.map(&:full_key), "glucose.tir_pct"
  end

  test "find_by_full_key looks up a metric by type and key" do
    metric = CatalogMetric.find_by_full_key("glucose.tir_pct")
    assert_equal "Time in Range 70-180", metric.name
    assert_equal "glucose.tir_pct", metric.full_key
    assert_nil CatalogMetric.find_by_full_key("ecg.tir_pct")
    assert_nil CatalogMetric.find_by_full_key("nonsense")
  end

  test "catalog metric names fit the latin1 user tables" do
    CatalogMetric.pluck(:name).each do |name|
      assert name.encode("ISO-8859-1"), name
    end
  end

  test "rejects an unknown aggregation and import method" do
    assert_not MeasurementType.new(key: "x", name: "X", aggregation: "hourly").valid?
    assert_not Device.new(key: "x", name: "X", import_method: "carrier_pigeon").valid?
  end
end
