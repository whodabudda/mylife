# Starts and stops a user's tracking of catalog metrics (Settings > Devices).
#
# Tracking links one of the user's Metric rows to a CatalogMetric. Imports
# save values into that metric. Stopping only removes the link: the metric
# and its history are kept, and tracking again relinks the same metric if
# its name and unit still match.
class CatalogTracking
  class Conflict < StandardError; end

  def initialize(duser)
    @duser = duser
  end

  # Metrics the user tracks, keyed by catalog_metric_id.
  def tracked
    @tracked ||= Metric.where(duser_id: @duser.id).where.not(catalog_metric_id: nil)
                       .includes(:unit).index_by(&:catalog_metric_id)
  end

  # Returns the user's metric for the catalog metric, creating or linking one.
  # Raises Conflict when the catalog name is taken by an incompatible metric.
  def track!(catalog_metric)
    unless trackable?(catalog_metric)
      raise Conflict, "#{catalog_metric.name} has no supported device yet."
    end

    existing = Metric.find_by(duser_id: @duser.id, catalog_metric_id: catalog_metric.id)
    return existing if existing

    same_name = Metric.find_by(name: catalog_metric.name, duser_id: [@duser.id, Duser.system_user])
    if same_name
      link_existing!(same_name, catalog_metric)
    else
      Metric.create!(
        name:           catalog_metric.name,
        description:    catalog_metric.description,
        unit:           catalog_metric.unit,
        duser_id:       @duser.id,
        series_type:    catalog_metric.series_type,
        visible:        true,
        catalog_metric: catalog_metric
      )
    end
  end

  # Removes the link; the metric and its entries stay.
  def untrack!(catalog_metric)
    Metric.where(duser_id: @duser.id, catalog_metric_id: catalog_metric.id)
          .update_all(catalog_metric_id: nil, updated_at: Time.current)
  end

  # Only metrics of a measurement type that an active device supplies.
  def trackable?(catalog_metric)
    catalog_metric.measurement_type.devices.active.exists?
  end

  private

  def link_existing!(metric, catalog_metric)
    if metric.duser_id != @duser.id
      raise Conflict, "#{metric.name} is already a system metric name."
    end
    if metric.catalog_metric_id.present?
      raise Conflict, "Your metric #{metric.name} already tracks another catalog metric."
    end
    if metric.unit_id != catalog_metric.unit_id
      raise Conflict, "You already have a metric named #{metric.name} measured in " \
                      "#{metric.unit.displ_name}, not #{catalog_metric.unit.displ_name}. " \
                      "Rename it on the Metrics page, then try again."
    end
    metric.update!(catalog_metric: catalog_metric)
    metric
  end
end
