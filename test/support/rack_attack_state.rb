# Rack::Attack keeps its rules, counts and bans for the whole process, so each test starts and ends without any.
module RackAttackState
  extend ActiveSupport::Concern

  # On the boundary of every period, as Rack::Attack counts in clock-aligned periods.
  ANCHOR = Time.utc(2025, 6, 18, 22)
  ADDRESS = "203.0.113.5"

  included do
    setup do
      travel_to ANCHOR

      @enabled, @store = Rack::Attack.enabled, Rack::Attack.cache.store
      Rack::Attack.enabled = true
      Rack::Attack.cache.store = ActiveSupport::Cache::MemoryStore.new
      Rack::Attack.clear_configuration
    end

    teardown do
      Rack::Attack.clear_configuration
      Rack::Attack.cache.store = @store
      Rack::Attack.enabled = @enabled
    end
  end

  private
    # The name of the rule that refused the request, or nil if it reached the app.
    def refused_by(path = "/", **options)
      env = env_for(path, **options)
      status, = Rack::Attack.new(->(_env) { [ 200, {}, [] ] }).call(env)

      assert_equal env.key?("rack.attack.matched"), status != 200
      env["rack.attack.matched"]
    end

    # Sets the path and query as they are, since Rack::MockRequest refuses malformed ones.
    def env_for(path, address: ADDRESS, method: "GET", query: "", **options)
      Rack::MockRequest.env_for("/", method: method, "REMOTE_ADDR" => address, **options)
        .merge("PATH_INFO" => path, "QUERY_STRING" => query, "action_dispatch.logger" => Rails.logger)
    end
end
