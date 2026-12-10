module Dexcom
  # Pulls recent readings for one connection and summarizes them per day.
  # Dexcom keeps the raw history, so each run fetches the trailing days again
  # and recomputes them; nothing raw is stored in My Life.
  #
  # For now the result is returned for display only. Saving daily values into
  # duser_metrics waits for stories 1.3 (decimal values) and 1.4 (source and
  # external_id, so re-syncing a day updates it).
  class Sync
    Result = Struct.new(:range_start, :range_end, :fetched_from, :reading_count, :days, keyword_init: true)

    DEFAULT_DAYS = 14

    def initialize(connection, client: Client.new, days: DEFAULT_DAYS)
      @connection = connection
      @client = client
      @days = days
    end

    def call
      range = with_token { |token| @client.data_range(token) }
      egvs_range = range["egvs"]
      if egvs_range.nil?
        @connection.update!(last_synced_at: Time.current, last_error: nil)
        return Result.new(reading_count: 0, days: [])
      end

      # dataRange times carry no offset; systemTime is UTC.
      range_start = Time.find_zone("UTC").parse(egvs_range.dig("start", "systemTime"))
      range_end = Time.find_zone("UTC").parse(egvs_range.dig("end", "systemTime"))
      # Start at a UTC midnight so the oldest local day is less likely to be cut.
      from = [range_start, (range_end - @days.days).beginning_of_day].max
      to = range_end + 1.second

      records = with_token { |token| @client.egvs(token, from, to) }
      readings = records.map { |r| reading(r) }.compact
      @connection.update!(last_synced_at: Time.current, last_error: nil)

      Result.new(range_start: range_start, range_end: range_end, fetched_from: from,
                 reading_count: readings.size, days: Glucose::DailySummary.new(readings).days)
    end

    private

    # Runs the block with a fresh access token; on a rejected token, forces a
    # refresh and retries once. A rejected refresh marks the connection.
    def with_token
      yield token!
    rescue Client::Unauthorized
      @connection.update!(access_expires_at: nil)
      yield token!
    end

    def token!
      @connection.fresh_access_token! { |refresh_token| @client.refresh(refresh_token) }
    rescue Client::ReconnectNeeded => e
      @connection.mark_needs_reconnect!(e.message)
      raise
    end

    # value is mg/dL (39 = below 40, 401 = above 400); null when no reading.
    # displayTime is the device's local time, so its date is the user's day.
    def reading(record)
      return nil if record["value"].nil? || record["systemTime"].blank? || record["displayTime"].blank?
      Glucose::DailySummary::Reading.new(
        date: Date.iso8601(record["displayTime"][0, 10]),
        at:   Time.find_zone("UTC").parse(record["systemTime"].delete_suffix("Z")),
        mgdl: record["value"].to_i
      )
    end
  end
end
