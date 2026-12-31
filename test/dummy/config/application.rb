require "bundler/setup"

require "action_controller/railtie"
require "action_view/railtie"
require "rails/test_unit/railtie"

require "propshaft"
require "importmap-rails" unless ENV["WITHOUT_IMPORTMAP"]
require "robot_bouncer"

module Dummy
  class Application < Rails::Application
    config.root = File.expand_path("..", __dir__)
    config.load_defaults 8.1
    config.eager_load = true
    config.action_dispatch.show_exceptions = :rescuable
  end
end
