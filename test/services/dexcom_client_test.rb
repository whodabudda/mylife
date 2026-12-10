require "test_helper"

class DexcomClientTest < ActiveSupport::TestCase
  # Records requests and returns queued [status, body] responses.
  class FakeTransport
    attr_reader :requests
    def initialize(*responses)
      @responses = responses
      @requests = []
    end

    def call(method, uri, headers, body)
      @requests << { method: method, uri: uri, headers: headers, body: body }
      @responses.shift || [200, { records: [] }.to_json]
    end
  end

  setup do
    @config = Dexcom::Config.new(client_id: "cid", client_secret: "sekret",
                                 redirect_uri: "http://10.0.0.72:3100/oauth/dexcom/callback")
  end

  def client(*responses)
    @transport = FakeTransport.new(*responses)
    Dexcom::Client.new(@config, transport: @transport)
  end

  test "authorize_url points at the sandbox login with the required parameters" do
    url = URI(client.authorize_url("st4te"))
    assert_equal "sandbox-api.dexcom.com", url.host
    assert_equal "/v3/oauth2/login", url.path
    q = URI.decode_www_form(url.query).to_h
    assert_equal({ "client_id" => "cid", "redirect_uri" => @config.redirect_uri,
                   "response_type" => "code", "scope" => "offline_access", "state" => "st4te" }, q)
  end

  test "exchange_code posts a form with the secret and returns tokens" do
    tokens = { access_token: "a", refresh_token: "r", expires_in: 7200 }.to_json
    assert_equal "a", client([200, tokens]).exchange_code("c0de")["access_token"]
    req = @transport.requests.first
    assert_equal :post, req[:method]
    assert_equal "/v3/oauth2/token", req[:uri].path
    form = URI.decode_www_form(req[:body]).to_h
    assert_equal %w(authorization_code c0de sekret), form.values_at("grant_type", "code", "client_secret")
  end

  test "a rejected refresh means the user must reconnect" do
    assert_raises(Dexcom::Client::ReconnectNeeded) do
      client([400, { error: "invalid_grant" }.to_json]).refresh("old")
    end
  end

  test "error messages keep the error code, not the response body" do
    err = assert_raises(Dexcom::Client::Error) do
      client([500, { error: "server_error", detail: "secret stuff" }.to_json]).data_range("t")
    end
    assert_equal "HTTP 500 server_error", err.message
  end

  test "a rejected access token raises Unauthorized" do
    assert_raises(Dexcom::Client::Unauthorized) { client([401, "{}"]).data_range("t") }
  end

  test "egvs splits long ranges into 30-day windows" do
    c = client([200, { records: [{ value: 1 }] }.to_json], [200, { records: [{ value: 2 }] }.to_json])
    records = c.egvs("tok", Time.utc(2026, 1, 1), Time.utc(2026, 2, 15))
    assert_equal [1, 2], records.map { |r| r["value"] }
    first, second = @transport.requests.map { |r| URI.decode_www_form(r[:uri].query).to_h }
    assert_equal ["2026-01-01T00:00:00", "2026-01-31T00:00:00"], first.values_at("startDate", "endDate")
    assert_equal ["2026-01-31T00:00:00", "2026-02-15T00:00:00"], second.values_at("startDate", "endDate")
    assert_equal "Bearer tok", @transport.requests.first[:headers]["Authorization"]
  end

  test "config reads the secret from a file and hides it from inspect" do
    file = Tempfile.new("secret")
    file.write("filesecret\n")
    file.close
    config = Dexcom::Config.from_env("DEXCOM_CLIENT_ID" => "id", "DEXCOM_REDIRECT_URI" => "http://x/cb",
                                     "DEXCOM_CLIENT_SECRET_FILE" => file.path)
    assert config.configured?
    assert_equal "filesecret", config.client_secret
    refute_includes config.inspect, "filesecret"
  ensure
    file&.unlink
  end
end
