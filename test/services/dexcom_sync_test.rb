require "test_helper"
require "rake"

class DexcomSyncTest < ActiveSupport::TestCase
  # Stands in for Dexcom::Client with canned responses.
  class FakeClient
    attr_reader :refreshed_with, :egvs_calls
    attr_accessor :unauthorized_once, :refresh_error

    def initialize(records)
      @records = records
      @egvs_calls = []
    end

    def refresh(token)
      raise refresh_error if refresh_error
      @refreshed_with = token
      { "access_token" => "new-access", "refresh_token" => "new-refresh", "expires_in" => 7200 }
    end

    def data_range(_token)
      if unauthorized_once
        self.unauthorized_once = false
        raise Dexcom::Client::Unauthorized, "expired"
      end
      { "egvs" => { "start" => { "systemTime" => "2026-02-01T00:00:00" },
                    "end"   => { "systemTime" => "2026-03-02T23:55:00" } } }
    end

    def egvs(token, from, to)
      @egvs_calls << [token, from, to]
      @records
    end
  end

  setup do
    TestSupport.system_duser
    Rails.application.load_tasks unless Rake::Task.task_defined?("catalog:seed")
    Rake::Task["catalog:seed"].reenable
    capture_io { Rake::Task["catalog:seed"].invoke }
    @connection = DeviceConnection.create!(
      duser: FactoryBot.create(:duser), device: Device.find_by!(key: "dexcom"), environment: "sandbox",
      access_token: "old-access", refresh_token: "old-refresh", access_expires_at: 1.hour.from_now)
  end

  # A full day of 5-minute readings in Dexcom's format, local time UTC-5.
  def records_for(date, value)
    start = Time.utc(date.year, date.month, date.day, 5)   # local midnight
    (0...288).map do |i|
      t = start + i * 5.minutes
      { "systemTime" => t.strftime("%Y-%m-%dT%H:%M:%SZ"),
        "displayTime" => (t - 5.hours).strftime("%Y-%m-%dT%H:%M:%S-05:00"),
        "value" => value, "unit" => "mg/dL", "status" => nil }
    end
  end

  test "summarizes days by local date and fetches the trailing 14 days" do
    client = FakeClient.new(records_for(Date.new(2026, 3, 1), 120) + [{ "systemTime" => "x", "displayTime" => "y", "value" => nil }])
    result = Dexcom::Sync.new(@connection, client: client).call

    assert_equal 288, result.reading_count
    assert_equal [Date.new(2026, 3, 1)], result.days.map(&:date)
    assert_equal 100.0, result.days.first.metrics["tir_pct"]
    _token, from, _to = client.egvs_calls.first
    assert_equal Time.utc(2026, 2, 16), from
    assert @connection.reload.last_synced_at
  end

  test "refreshes an expiring token first and stores the new pair" do
    @connection.update!(access_expires_at: 1.minute.from_now)
    client = FakeClient.new([])
    Dexcom::Sync.new(@connection, client: client).call
    assert_equal "old-refresh", client.refreshed_with
    @connection.reload
    assert_equal ["new-access", "new-refresh"], [@connection.access_token, @connection.refresh_token]
  end

  test "retries once with a refreshed token when the access token is rejected" do
    client = FakeClient.new([])
    client.unauthorized_once = true
    Dexcom::Sync.new(@connection, client: client).call
    assert_equal "old-refresh", client.refreshed_with
  end

  test "a rejected refresh marks the connection as needing reconnect" do
    @connection.update!(access_expires_at: nil)
    client = FakeClient.new([])
    client.refresh_error = Dexcom::Client::ReconnectNeeded.new("HTTP 400 invalid_grant", 400)
    assert_raises(Dexcom::Client::ReconnectNeeded) { Dexcom::Sync.new(@connection, client: client).call }
    assert_equal "needs_reconnect", @connection.reload.status
  end

  test "tokens are encrypted in the database" do
    raw = DeviceConnection.connection.select_value(
      "SELECT refresh_token FROM device_connections WHERE id = #{@connection.id}")
    refute_includes raw, "old-refresh"
    assert_equal "old-refresh", @connection.reload.refresh_token
  end

  # Tracks glucose catalog metrics for the connection's user.
  def track(*keys)
    tracking = CatalogTracking.new(@connection.duser)
    keys.map { |k| tracking.track!(CatalogMetric.find_by_full_key("glucose.#{k}")) }
  end

  test "saves each complete day into the tracked glucose metrics only" do
    tir, mean = track("tir_pct", "mean_mgdl")
    records = records_for(Date.new(2026, 3, 1), 120) + records_for(Date.new(2026, 3, 2), 200)
    result = Dexcom::Sync.new(@connection, client: FakeClient.new(records)).call

    assert_equal 4, result.import.saved        # 2 days x 2 tracked metrics
    assert_equal 2, result.import.days
    assert_includes result.import.untracked_keys, "cv_pct"
    entries = DuserMetric.where(duser_id: @connection.duser_id, source: "dexcom")
    assert_equal 4, entries.count
    assert_equal [100.0, 0.0], [tir, tir].zip(%w(2026-03-01 2026-03-02)).map { |m, d|
      entries.find_by!(metric_id: m.id, external_id: d).value.to_f }
    day1 = entries.find_by!(metric_id: mean.id, external_id: "2026-03-01")
    assert_equal 120, day1.value
    assert_equal Time.utc(2026, 3, 1, 12), day1.occur_dttm
  end

  test "syncing again updates the same days instead of adding entries" do
    track("mean_mgdl")
    Dexcom::Sync.new(@connection, client: FakeClient.new(records_for(Date.new(2026, 3, 1), 120))).call
    Dexcom::Sync.new(@connection, client: FakeClient.new(records_for(Date.new(2026, 3, 1), 130))).call
    entries = DuserMetric.where(duser_id: @connection.duser_id, source: "dexcom")
    assert_equal 1, entries.count
    assert_equal 130, entries.first.value
  end

  test "partial days are not saved" do
    track("mean_mgdl")
    partial = records_for(Date.new(2026, 3, 1), 120).first(100)   # 35% wear
    result = Dexcom::Sync.new(@connection, client: FakeClient.new(partial)).call
    assert_equal 0, result.import.saved
    assert_equal 0, DuserMetric.where(source: "dexcom").count
  end

  test "nothing is saved when no glucose metric is tracked" do
    result = Dexcom::Sync.new(@connection, client: FakeClient.new(records_for(Date.new(2026, 3, 1), 120))).call
    assert_equal 0, result.import.saved
    assert_equal 9, result.import.untracked_keys.size
  end
end
