require "test_helper"
require "rake"

# Settings > Devices: listing the catalog and tracking catalog metrics.
class DevicesControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    TestSupport.system_duser
    Rails.application.load_tasks unless Rake::Task.task_defined?("catalog:seed")
    Rake::Task["catalog:seed"].reenable
    capture_io { Rake::Task["catalog:seed"].invoke }

    @duser = FactoryBot.create(:duser)
    @other = FactoryBot.create(:duser)
    @qrs = CatalogMetric.find_by_full_key("ecg.qrs_ms")
    @tir = CatalogMetric.find_by_full_key("glucose.tir_pct")
    sign_in @duser
  end

  test "requires sign-in" do
    sign_out @duser
    get devices_path
    assert_redirected_to new_duser_session_path
  end

  test "lists measurement types, devices and metrics" do
    Device.find_by!(key: "dexcom").update!(active: false)
    get devices_path
    assert_response :success
    assert_select "#type-ecg", text: /KardiaMobile 6L/
    assert_select "#type-ecg", text: /EKG QRS Duration/
    assert_select "#type-glucose", text: /No supported device yet/
    assert_select "#type-glucose form", count: 0   # nothing trackable without a device
  end

  test "track creates the user's metric linked to the catalog metric" do
    assert_difference -> { Metric.where(duser_id: @duser.id).count }, 1 do
      post track_device_metric_path, params: { catalog_metric_id: @qrs.id }
    end
    metric = Metric.find_by!(duser_id: @duser.id, catalog_metric_id: @qrs.id)
    assert_equal "EKG QRS Duration", metric.name
    assert_equal @qrs.unit_id, metric.unit_id
    assert_redirected_to devices_path(anchor: "type-ecg")

    get devices_path
    assert_select "#type-ecg form[action='#{untrack_device_metric_path}']", count: 1
  end

  test "tracking twice does not create a second metric" do
    post track_device_metric_path, params: { catalog_metric_id: @qrs.id }
    assert_no_difference -> { Metric.count } do
      post track_device_metric_path, params: { catalog_metric_id: @qrs.id }
    end
  end

  test "links an existing metric with the same name and unit" do
    mine = FactoryBot.create(:metric, name: "EKG QRS Duration", unit: @qrs.unit, duser_id: @duser.id)
    assert_no_difference -> { Metric.count } do
      post track_device_metric_path, params: { catalog_metric_id: @qrs.id }
    end
    assert_equal @qrs.id, mine.reload.catalog_metric_id
  end

  test "refuses when the user's metric of that name has a different unit" do
    other_unit = FactoryBot.create(:unit)
    mine = FactoryBot.create(:metric, name: "EKG QRS Duration", unit: other_unit, duser_id: @duser.id)
    assert_no_difference -> { Metric.count } do
      post track_device_metric_path, params: { catalog_metric_id: @qrs.id }
    end
    assert_nil mine.reload.catalog_metric_id
    assert_match(/Rename it/, flash[:alert])
  end

  test "another user's same-named metric does not block tracking" do
    FactoryBot.create(:metric, name: "EKG QRS Duration", unit: @qrs.unit, duser_id: @other.id)
    post track_device_metric_path, params: { catalog_metric_id: @qrs.id }
    assert Metric.exists?(duser_id: @duser.id, catalog_metric_id: @qrs.id)
  end

  test "cannot track a metric whose measurement type has no device" do
    Device.find_by!(key: "dexcom").update!(active: false)
    assert_no_difference -> { Metric.count } do
      post track_device_metric_path, params: { catalog_metric_id: @tir.id }
    end
    assert_match(/no supported device/, flash[:alert])
  end

  test "glucose metrics are trackable once a CGM device is active" do
    assert_difference -> { Metric.where(duser_id: @duser.id).count }, 1 do
      post track_device_metric_path, params: { catalog_metric_id: @tir.id }
    end
  end

  test "stop tracking keeps the metric and its history and only affects this user" do
    post track_device_metric_path, params: { catalog_metric_id: @qrs.id }
    metric = Metric.find_by!(duser_id: @duser.id, catalog_metric_id: @qrs.id)
    entry = DuserMetric.create!(duser_id: @duser.id, metric: metric, value: 97, occur_dttm: Time.current)

    sign_in @other
    post track_device_metric_path, params: { catalog_metric_id: @qrs.id }
    sign_in @duser

    post untrack_device_metric_path, params: { catalog_metric_id: @qrs.id }
    assert_nil metric.reload.catalog_metric_id
    assert DuserMetric.exists?(entry.id)
    assert Metric.exists?(duser_id: @other.id, catalog_metric_id: @qrs.id)

    # Tracking again relinks the same metric.
    assert_no_difference -> { Metric.count } do
      post track_device_metric_path, params: { catalog_metric_id: @qrs.id }
    end
    assert_equal @qrs.id, metric.reload.catalog_metric_id
  end
end
