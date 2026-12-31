require "bundler/setup"

require "active_model/railtie"
require "action_controller/railtie"
require "action_view/railtie"
require "rails/test_unit/railtie"

require "propshaft" unless ENV["WITHOUT_PROPSHAFT"]
require "importmap-rails" unless ENV["WITHOUT_IMPORTMAP"]
require "stimulus-rails"
require "turbo-rails"
require "robot_bouncer"

module Dummy
  class Application < Rails::Application
    config.root = File.expand_path("..", __dir__)
    config.load_defaults 8.1
    config.eager_load = true
    config.action_dispatch.show_exceptions = :rescuable
    config.action_controller.allow_forgery_protection = false
    config.x.morphing = false

    if ENV["WITH_OVERRIDES"]
      paths["app/views"] = [ "overrides/views", "app/views" ]
      paths["config/locales"] = "overrides/locales"
    end
  end
end
