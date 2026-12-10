# A user's OAuth connection to a vendor cloud. My Life is the client: it holds
# the vendor's tokens (encrypted) and starts every request. See
# docs/planning/technical_aspects.md Q1 and docs/planning/mcp_server.md §0a.
class DeviceConnection < ActiveRecord::Base
  STATUSES = %w(connected needs_reconnect).freeze
  REFRESH_MARGIN = 5.minutes

  belongs_to :duser
  belongs_to :device

  encrypts :access_token
  encrypts :refresh_token

  validates :status, inclusion: { in: STATUSES }
  validates :environment, inclusion: { in: %w(sandbox production) }
  validates :device_id, uniqueness: { scope: :duser_id }

  def connected?
    status == "connected"
  end

  # Saves tokens from a vendor token response (code exchange or refresh).
  def store_tokens!(tokens)
    update!(
      access_token:      tokens.fetch("access_token"),
      refresh_token:     tokens.fetch("refresh_token"),
      access_expires_at: Time.current + tokens.fetch("expires_in").to_i.seconds,
      status:            "connected",
      last_error:        nil
    )
  end

  # Returns a usable access token, refreshing it first if it is about to
  # expire. Refresh tokens are single-use, so the row is locked while
  # refreshing and the new pair is saved before anything else happens.
  # `refresher` receives the refresh token and returns the token response.
  def fresh_access_token!(&refresher)
    with_lock do
      if access_expires_at.nil? || access_expires_at < Time.current + REFRESH_MARGIN
        store_tokens!(refresher.call(refresh_token))
      end
      access_token
    end
  end

  def mark_needs_reconnect!(message)
    update!(status: "needs_reconnect", last_error: message.to_s.truncate(250))
  end
end
