module RobotBouncer
  class Engine < ::Rails::Engine
    isolate_namespace RobotBouncer

    # Before importmap-rails draws the pins. Sprockets would raise on every page with the importmap, as it serves
    # only the files it is told to.
    initializer "robot_bouncer.importmap", before: "importmap" do |app|
      if app.config.respond_to?(:importmap) && defined?(::Propshaft)
        app.config.importmap.paths << Engine.root.join("config/importmap.rb")
      end
    end
  end
end
