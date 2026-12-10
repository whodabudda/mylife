require_relative "boot"

require "rails/all"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module Mylife
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 7.2

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # config.time_zone = "Central Time (US & Canada)"
    # config.eager_load_paths << Rails.root.join("extras")
    # app/classes is autoloaded automatically (every app/* subdirectory is).
    config.autoload_lib(ignore: %w[assets tasks])

    # The app relies on rails-ujs remote forms (Turbo Drive is disabled), so keep
    # form_with generating data-remote="true" as it did before load_defaults 6.1.
    config.action_view.form_with_generates_remote_forms = true

    # Active Record encryption (device tokens in device_connections). Keys come
    # from the environment (docker/app.env in the Docker dev env); the test
    # environment sets fixed keys. Without keys, only encrypted columns fail.
    config.active_record.encryption.primary_key = ENV["ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY"]
    config.active_record.encryption.deterministic_key = ENV["ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY"]
    config.active_record.encryption.key_derivation_salt = ENV["ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT"]
  end
end
