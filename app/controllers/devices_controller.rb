# Settings > Devices: the supported devices, what they measure, and which of
# the catalog metrics the signed-in user tracks.
class DevicesController < ApplicationController
  before_action :authenticate_duser!
  before_action :set_catalog_metric, only: [:track, :untrack]

  def index
    @measurement_types = MeasurementType.includes(:devices, catalog_metrics: :unit).order(:name)
    @tracking = CatalogTracking.new(current_duser)
    @connections = DeviceConnection.where(duser_id: current_duser.id).index_by(&:device_id)
  end

  def track
    metric = CatalogTracking.new(current_duser).track!(@catalog_metric)
    redirect_to devices_path(anchor: anchor), notice: "Tracking #{metric.name}."
  rescue CatalogTracking::Conflict => e
    redirect_to devices_path(anchor: anchor), alert: e.message
  end

  def untrack
    CatalogTracking.new(current_duser).untrack!(@catalog_metric)
    redirect_to devices_path(anchor: anchor),
                notice: "Stopped tracking #{@catalog_metric.name}. Its history is kept on the Metrics page."
  end

  private

  def set_catalog_metric
    @catalog_metric = CatalogMetric.find(params[:catalog_metric_id])
  end

  def anchor
    "type-#{@catalog_metric.measurement_type.key}"
  end
end
