# Links a device to a measurement type it supplies.
class DeviceMeasurementType < ActiveRecord::Base
  belongs_to :device
  belongs_to :measurement_type

  validates :measurement_type_id, uniqueness: { scope: :device_id }
end
