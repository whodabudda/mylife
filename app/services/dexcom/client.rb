require "net/http"
require "json"

module Dexcom
  # Calls the Dexcom API v3 (https://developer.dexcom.com). My Life is the
  # OAuth client: every request here goes from My Life to Dexcom.
  class Client
    class Error < StandardError
      attr_reader :status
      def initialize(message, status = nil)
        super(message)
        @status = status
      end
    end
    # The refresh token was rejected (revoked, expired, already used): the
    # user must reconnect.
    class ReconnectNeeded < Error; end
    # The access token was rejected; refresh and retry once.
    class Unauthorized < Error; end

    MAX_WINDOW = 30.days   # Dexcom's limit per /egvs request

    # `transport` takes (method, URI, headers, body) and returns
    # [status, body]; tests pass a fake.
    def initialize(config = Config.from_env, transport: method(:net_http))
      @config = config
      @transport = transport
    end

    def authorize_url(state)
      query = URI.encode_www_form(client_id: @config.client_id, redirect_uri: @config.redirect_uri,
                                  response_type: "code", scope: "offline_access", state: state)
      "#{@config.base_url}/v3/oauth2/login?#{query}"
    end

    def exchange_code(code)
      token_request(grant_type: "authorization_code", code: code, redirect_uri: @config.redirect_uri)
    rescue ReconnectNeeded => e
      raise Error.new("Dexcom rejected the sign-in code (#{e.message})", e.status)
    end

    def refresh(refresh_token)
      token_request(grant_type: "refresh_token", refresh_token: refresh_token)
    end

    def data_range(access_token)
      get("/v3/users/self/dataRange", access_token)
    end

    # Readings with startDate inclusive, endDate exclusive (UTC), split into
    # windows of at most 30 days.
    def egvs(access_token, from, to)
      records = []
      window_start = from
      while window_start < to
        window_end = [window_start + MAX_WINDOW, to].min
        body = get("/v3/users/self/egvs", access_token,
                   startDate: iso(window_start), endDate: iso(window_end))
        records.concat(body.fetch("records", []))
        window_start = window_end
      end
      records
    end

    private

    def iso(time)
      time.utc.strftime("%Y-%m-%dT%H:%M:%S")
    end

    def token_request(params)
      form = params.merge(client_id: @config.client_id, client_secret: @config.client_secret)
      status, body = @transport.call(:post, URI("#{@config.base_url}/v3/oauth2/token"),
                                     { "Content-Type" => "application/x-www-form-urlencoded" },
                                     URI.encode_www_form(form))
      return parse(body) if status == 200
      raise ReconnectNeeded.new(error_text(body, status), status) if [400, 401].include?(status)
      raise Error.new(error_text(body, status), status)
    end

    def get(path, access_token, query = nil)
      uri = URI("#{@config.base_url}#{path}")
      uri.query = URI.encode_www_form(query) if query
      status, body = @transport.call(:get, uri, { "Authorization" => "Bearer #{access_token}" }, nil)
      return parse(body) if status == 200
      raise Unauthorized.new("Dexcom rejected the access token", status) if status == 401
      raise Error.new(error_text(body, status), status)
    end

    def parse(body)
      JSON.parse(body)
    rescue JSON::ParserError
      raise Error, "Dexcom returned an unreadable response"
    end

    # Dexcom error bodies can echo request details; keep only the error code.
    def error_text(body, status)
      code = (JSON.parse(body)["error"] rescue nil)
      ["HTTP #{status}", code].compact.join(" ")
    end

    def net_http(method, uri, headers, body)
      Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 10, read_timeout: 30) do |http|
        request = method == :post ? Net::HTTP::Post.new(uri) : Net::HTTP::Get.new(uri)
        headers.each { |k, v| request[k] = v }
        request.body = body if body
        response = http.request(request)
        [response.code.to_i, response.body]
      end
    end
  end
end
