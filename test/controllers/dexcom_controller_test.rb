require "test_helper"
require "rake"
require "minitest/mock"

class DexcomControllerTest < ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers

  ENV_KEYS = %w(DEXCOM_CLIENT_ID DEXCOM_CLIENT_SECRET DEXCOM_CLIENT_SECRET_FILE DEXCOM_REDIRECT_URI DEXCOM_ENV).freeze

  setup do
    @saved_env = ENV.to_h.slice(*ENV_KEYS)
    ENV.update("DEXCOM_CLIENT_ID" => "cid", "DEXCOM_CLIENT_SECRET" => "sekret",
               "DEXCOM_REDIRECT_URI" => "http://www.example.com/oauth/dexcom/callback", "DEXCOM_ENV" => "sandbox")
    ENV.delete("DEXCOM_CLIENT_SECRET_FILE")

    TestSupport.system_duser
    Rails.application.load_tasks unless Rake::Task.task_defined?("catalog:seed")
    Rake::Task["catalog:seed"].reenable
    capture_io { Rake::Task["catalog:seed"].invoke }
    @duser = FactoryBot.create(:duser)
    @dexcom = Device.find_by!(key: "dexcom")
    sign_in @duser
  end

  teardown do
    ENV_KEYS.each { |k| ENV.delete(k) }
    ENV.update(@saved_env)
  end

  # Runs the block with Dexcom::Client.new returning `fake`.
  def with_client(fake, &block)
    Dexcom::Client.stub(:new, ->(*_args, **_kw) { fake }, &block)
  end

  def start_connect
    post dexcom_connect_path
    URI.decode_www_form(URI(response.location).query).to_h.fetch("state")
  end

  test "connect redirects to the Dexcom sandbox login with a state" do
    post dexcom_connect_path
    assert_response :redirect
    assert response.location.start_with?("https://sandbox-api.dexcom.com/v3/oauth2/login?")
    assert_match(/client_id=cid/, response.location)
  end

  test "callback with the right state stores encrypted tokens" do
    state = start_connect
    fake = Minitest::Mock.new
    fake.expect(:exchange_code, { "access_token" => "a", "refresh_token" => "r", "expires_in" => 7200 }, ["c0de"])
    with_client(fake) { get dexcom_callback_path, params: { code: "c0de", state: state } }
    fake.verify

    connection = DeviceConnection.find_by!(duser_id: @duser.id, device: @dexcom)
    assert_equal "r", connection.refresh_token
    assert connection.connected?
    assert_equal "Dexcom connected.", flash[:notice]
  end

  test "callback with a wrong or missing state is refused" do
    start_connect
    get dexcom_callback_path, params: { code: "c0de", state: "forged" }
    assert_match(/could not be verified/, flash[:alert])
    get dexcom_callback_path, params: { code: "c0de" }
    assert_match(/could not be verified/, flash[:alert])
    assert_not DeviceConnection.exists?
  end

  test "a state can be used only once" do
    state = start_connect
    fake = Minitest::Mock.new
    fake.expect(:exchange_code, { "access_token" => "a", "refresh_token" => "r", "expires_in" => 7200 }, ["c0de"])
    with_client(fake) { get dexcom_callback_path, params: { code: "c0de", state: state } }
    get dexcom_callback_path, params: { code: "c0de", state: state }
    assert_match(/could not be verified/, flash[:alert])
  end

  test "denied access shows a message" do
    start_connect
    get dexcom_callback_path, params: { error: "access_denied" }
    assert_equal "Dexcom access was not approved.", flash[:alert]
  end

  test "not configured on the server" do
    ENV.delete("DEXCOM_CLIENT_ID")
    post dexcom_connect_path
    assert_equal "Dexcom is not configured on this server.", flash[:alert]
  end

  test "devices page shows connect, then connected controls" do
    get devices_path
    assert_select "form[action='#{dexcom_connect_path}']"
    DeviceConnection.create!(duser: @duser, device: @dexcom, environment: "sandbox",
                             access_token: "a", refresh_token: "r", access_expires_at: 1.hour.from_now)
    get devices_path
    assert_select "form[action='#{dexcom_sync_path}']"
    assert_select "#type-glucose", text: /Sandbox \(test data\)/
  end

  test "sync shows the daily preview and disconnect forgets the tokens" do
    DeviceConnection.create!(duser: @duser, device: @dexcom, environment: "sandbox",
                             access_token: "a", refresh_token: "r", access_expires_at: 1.hour.from_now)
    result = Dexcom::Sync::Result.new(range_start: Time.utc(2026, 2, 1), range_end: Time.utc(2026, 3, 2),
                                      fetched_from: Time.utc(2026, 2, 16), reading_count: 288,
                                      days: Glucose::DailySummary.new([]).days)
    sync = Minitest::Mock.new
    sync.expect(:call, result)
    Dexcom::Sync.stub(:new, ->(*_args, **_kw) { sync }) { post dexcom_sync_path }
    assert_response :success
    assert_match(/Nothing was saved/, response.body)   # no glucose metrics tracked

    post dexcom_disconnect_path
    assert_not DeviceConnection.exists?(duser_id: @duser.id)
  end

  test "another user cannot sync my connection" do
    DeviceConnection.create!(duser: @duser, device: @dexcom, environment: "sandbox",
                             access_token: "a", refresh_token: "r", access_expires_at: 1.hour.from_now)
    sign_in FactoryBot.create(:duser)
    post dexcom_sync_path
    assert_equal "Dexcom is not connected.", flash[:alert]
  end
end
