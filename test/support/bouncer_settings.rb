module BouncerSettings
  extend ActiveSupport::Concern

  SETTINGS = %i[ @support_email @minimum_fill_time @verifier_name @require_script ]

  included do
    setup { @settings = SETTINGS.index_with { |name| RobotBouncer.instance_variable_get(name) } }
    teardown { @settings.each { |name, value| RobotBouncer.instance_variable_set(name, value) } }
  end
end
