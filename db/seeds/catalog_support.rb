# Helpers for the catalog seed files (db/seeds/catalog/, db/seeds/devices/),
# loaded first by `rails catalog:seed`.
#
# Everything is found by its stable key and updated in place, so seeding is
# safe to rerun. Nothing is deleted, and users' own metrics are never touched.
module CatalogSeed
  module_function

  # Finds or creates system units. `units` maps the unit string used in the
  # catalog files to { name:, displ_name: }; existing system units are reused
  # by name. Returns { "ms" => Unit, ... }.
  def units(units)
    system_id = Duser.system_user
    units.transform_values do |attrs|
      Unit.find_by(name: attrs[:name], duser_id: system_id) ||
        Unit.create!(attrs.merge(duser_id: system_id))
    end
  end

  # Creates or updates a measurement type and its catalog metrics.
  # Each metric row: [key, default name, unit string, experimental, description].
  # Position follows the order given.
  def measurement_type(key:, name:, aggregation:, description:, units:, metrics:)
    type = MeasurementType.find_or_initialize_by(key: key)
    type.update!(name: name, aggregation: aggregation, description: description)

    metrics.each_with_index do |(metric_key, metric_name, unit, experimental, metric_description), i|
      metric = type.catalog_metrics.find_or_initialize_by(key: metric_key)
      metric.update!(name: metric_name, unit: units.fetch(unit), experimental: experimental,
                     description: metric_description, series_type: "metric", position: i + 1)
    end

    puts "#{type.name}: #{type.catalog_metrics.count} catalog metrics"
    type
  end

  # Creates or updates a device and links it to measurement types by key.
  def device(key:, measurement_types:, **attrs)
    device = Device.find_or_initialize_by(key: key)
    device.update!(attrs)
    measurement_types.each do |type_key|
      device.device_measurement_types.find_or_create_by!(
        measurement_type: MeasurementType.find_by!(key: type_key))
    end
    puts "#{device.name}: supplies #{device.measurement_types.pluck(:key).join(', ')}"
    device
  end
end
