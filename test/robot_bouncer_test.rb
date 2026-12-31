require "test_helper"
require "open3"
require "tmpdir"

class RobotBouncerTest < ActiveSupport::TestCase
  test "loading the gem adds the Rack::Attack middleware once" do
    assert_equal 1, Rails.application.middleware.count { |middleware| middleware.klass == Rack::Attack }
  end

  test "the gemspec lists its files from any folder and without git" do
    files = gemspec_files_without_git

    %w[
      app/assets/javascripts/robot_bouncer/bot_check_controller.js app/assets/stylesheets/robot_bouncer.css
      app/views/robot_bouncer/_bot_check.html.erb config/importmap.rb config/locales/en.yml config/locales/pt.yml
      lib/robot_bouncer/engine.rb lib/robot_bouncer/test_helper.rb README.md
    ].each { |file| assert_includes files, file }
    assert_empty files.grep(%r{\A(test|bin|\.github)/})
  end

  private
    def gemspec_files_without_git
      gemspec = File.expand_path("../robot_bouncer.gemspec", __dir__)
      script = "puts Gem::Specification.load(ARGV.first).files"
      output, errors, status = Open3.capture3({ "PATH" => "" }, RbConfig.ruby, "-e", script, gemspec, chdir: Dir.tmpdir)

      assert status.success?, errors
      output.lines(chomp: true)
    end
end
