ENV['RAILS_ENV'] ||= 'test'
require File.expand_path('../../config/environment', __FILE__)
require 'rails/test_help'

module TestSupport
  # Rows owned by the system user (Duser.system_user, id 1) need that Duser to
  # exist now that belongs_to is required (load_defaults >= 5.0).
  def self.system_duser
    Duser.find_by(id: Duser.system_user) ||
      FactoryBot.create(:duser, :with_specific_id, specific_id: Duser.system_user)
  end

  # Records created in minitest-hooks before(:all) blocks live outside the
  # per-test transactions, so they must be removed explicitly. Duser's
  # dependent: :delete_all on metrics only removes join rows, which is why
  # Duser.destroy_all alone left orphaned Metrics behind.
  def self.clean_database!
    # Order follows foreign keys: metrics reference catalog_metrics, which
    # reference units; device_connections reference devices.
    [DeviceConnection, Review, DuserMetric, Metric,
     DeviceMeasurementType, CatalogMetric, MeasurementType, Device,
     Unit, DuserRole, Duser].each(&:delete_all)
  end
end

# The test database is scratch space; start every run from empty tables so
# leftovers from an interrupted run can't skew record counts.
TestSupport.clean_database!

class ActiveSupport::TestCase
  # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
  fixtures :all

  # Add more helper methods to be used by all tests here...
end
