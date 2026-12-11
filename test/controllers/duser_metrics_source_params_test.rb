require "test_helper"

# Story 1.4: requests from the web UI can never set source or external_id.
class DuserMetricsSourceParamsTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  setup do
    @duser = FactoryBot.create(:duser)
    @metric = FactoryBot.create(:metric, duser_id: @duser.id, series_type: "metric")
    sign_in @duser
  end

  def imported_entry
    DuserMetric.upsert_from_source!(duser: @duser, metric: @metric, source: "dexcom",
                                    external_id: "2026-03-01", value: 70, occur_dttm: 1.day.ago)
  end

  test "a new web entry is manual even if the request says otherwise" do
    post duser_metrics_path, xhr: true, params: { duser_metric: {
      metric_id: @metric.id, value: "12.5", occur_dttm: Time.current, source: "dexcom", external_id: "x" } }
    entry = DuserMetric.where(duser_id: @duser.id).last
    assert_equal 12.5, entry.value
    assert_equal ["manual", nil], [entry.source, entry.external_id]
  end

  test "table and modal edits keep an imported entry's source and key" do
    entry = imported_entry
    patch duser_metric_path(entry), xhr: true,
          params: { duser_metrics: { entry.id.to_s => { value: "71", source: "manual", external_id: "y" } } }
    patch duser_metric_path(entry), xhr: true,
          params: { duser_metric: { value: "72", source: "manual", external_id: "z" } }
    entry.reload
    assert_equal 72, entry.value
    assert_equal ["dexcom", "2026-03-01"], [entry.source, entry.external_id]
  end

  test "cloning an imported entry creates a manual entry" do
    entry = imported_entry
    assert_difference -> { DuserMetric.count }, 1 do
      post duser_metrics_create_path(clone_id: entry.id), xhr: true
    end
    copy = DuserMetric.order(:id).last
    assert_equal ["manual", nil], [copy.source, copy.external_id]
  end
end
