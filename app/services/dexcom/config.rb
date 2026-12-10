module Dexcom
  # Dexcom API settings from the environment (docker/dexcom.env, plus the
  # client secret as a file: docker/dexcom.dev.key mounted by Compose).
  class Config
    BASE_URLS = {
      "sandbox"    => "https://sandbox-api.dexcom.com",
      "production" => "https://api.dexcom.com",   # US
    }.freeze

    attr_reader :client_id, :redirect_uri, :environment

    def self.from_env(env = ENV)
      secret = env["DEXCOM_CLIENT_SECRET"].presence
      file = env["DEXCOM_CLIENT_SECRET_FILE"].presence
      secret ||= File.read(file).strip if file && File.readable?(file)
      new(client_id: env["DEXCOM_CLIENT_ID"], client_secret: secret,
          redirect_uri: env["DEXCOM_REDIRECT_URI"], environment: env.fetch("DEXCOM_ENV", "sandbox"))
    end

    def initialize(client_id:, client_secret:, redirect_uri:, environment: "sandbox")
      @client_id = client_id
      @client_secret = client_secret
      @redirect_uri = redirect_uri
      @environment = environment
    end

    def configured?
      [@client_id, @client_secret, @redirect_uri].all?(&:present?) && BASE_URLS.key?(@environment)
    end

    def base_url
      BASE_URLS.fetch(@environment)
    end

    # Used only in token requests; never logged or shown.
    def client_secret
      @client_secret
    end

    def inspect
      "#<Dexcom::Config #{@environment} client_id=#{@client_id.present? ? 'set' : 'missing'}>"
    end
  end
end
