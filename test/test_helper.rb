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
end

class ActiveSupport::TestCase
  # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
  fixtures :all

  # Add more helper methods to be used by all tests here...
end
