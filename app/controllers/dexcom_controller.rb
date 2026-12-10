# Connects a user's Dexcom account (My Life is the OAuth client), and runs a
# sync on request. Directions:
#   connect:  browser -> Dexcom login (user approves there)
#   callback: Dexcom -> browser -> My Life with a one-time code;
#             My Life -> Dexcom to swap the code for tokens
#   sync:     My Life -> Dexcom (pull readings)
class DexcomController < ApplicationController
  before_action :authenticate_duser!
  before_action :require_config
  before_action :set_connection, only: [:sync, :disconnect]

  def connect
    session[:dexcom_oauth_state] = state = SecureRandom.urlsafe_base64(32)
    redirect_to client.authorize_url(state), allow_other_host: true
  end

  def callback
    expected = session.delete(:dexcom_oauth_state)
    if params[:error].present?
      return redirect_to devices_path(anchor: "type-glucose"), alert: "Dexcom access was not approved."
    end
    unless expected.present? && params[:state].present? &&
           ActiveSupport::SecurityUtils.secure_compare(expected, params[:state].to_s)
      return redirect_to devices_path(anchor: "type-glucose"),
                         alert: "The Dexcom sign-in could not be verified. Please try connecting again."
    end

    tokens = client.exchange_code(params[:code].to_s)
    connection = DeviceConnection.find_or_initialize_by(duser_id: current_duser.id, device: dexcom_device)
    connection.environment = dexcom_config.environment
    connection.store_tokens!(tokens)
    redirect_to devices_path(anchor: "type-glucose"), notice: "Dexcom connected."
  rescue Dexcom::Client::Error => e
    logger.warn "Dexcom code exchange failed: #{e.message}"
    redirect_to devices_path(anchor: "type-glucose"), alert: "Dexcom connection failed (#{e.message})."
  end

  def sync
    @result = Dexcom::Sync.new(@connection, client: client).call
    @tracked = CatalogTracking.new(current_duser).tracked
    @catalog = MeasurementType.find_by!(key: "glucose").catalog_metrics.includes(:unit)
    render :sync
  rescue Dexcom::Client::ReconnectNeeded
    redirect_to devices_path(anchor: "type-glucose"),
                alert: "Your Dexcom connection has expired. Please reconnect."
  rescue Dexcom::Client::Error => e
    @connection.update!(last_error: e.message.truncate(250))
    redirect_to devices_path(anchor: "type-glucose"), alert: "Dexcom sync failed (#{e.message})."
  end

  # Forgets the tokens. Dexcom offers no revoke call; users can also remove
  # access from their Dexcom account.
  def disconnect
    @connection.destroy!
    redirect_to devices_path(anchor: "type-glucose"), notice: "Dexcom disconnected."
  end

  private

  def dexcom_config
    @dexcom_config ||= Dexcom::Config.from_env
  end

  def client
    @client ||= Dexcom::Client.new(dexcom_config)
  end

  def dexcom_device
    Device.find_by!(key: "dexcom")
  end

  def require_config
    return if dexcom_config.configured?
    redirect_to devices_path(anchor: "type-glucose"), alert: "Dexcom is not configured on this server."
  end

  def set_connection
    @connection = DeviceConnection.find_by!(duser_id: current_duser.id, device: dexcom_device)
  rescue ActiveRecord::RecordNotFound
    redirect_to devices_path(anchor: "type-glucose"), alert: "Dexcom is not connected."
  end
end
