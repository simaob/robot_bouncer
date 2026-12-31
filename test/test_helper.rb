ENV["RAILS_ENV"] = "test"

require_relative "dummy/config/environment"
require "rails/test_help"
require "robot_bouncer/test_helper"
require_relative "support/bouncer_settings"
require_relative "support/rack_attack_state"
require_relative "support/separate_app"
