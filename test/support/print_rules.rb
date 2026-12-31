require_relative "../dummy/config/environment"

puts JSON.generate(
  rules: %i[ safelists blocklists throttles tracks ].flat_map { |type| Rack::Attack.public_send(type).keys },
  logging: %w[ blocklist throttle ].any? { |type| ActiveSupport::Notifications.notifier.listening?("#{type}.rack_attack") }
)
