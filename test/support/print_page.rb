require_relative "../dummy/config/environment"

response = Rack::MockRequest.new(Rails.application).get("http://www.example.com#{ARGV.fetch(0, "/")}")

puts JSON.generate(
  status: response.status,
  body: response.body,
  importmap_files: $LOADED_FEATURES.grep(/importmap/)
)
