require "test_helper"
require "open3"
require "tmpdir"

class RobotBouncerTest < ActiveSupport::TestCase
  test "loading the gem adds the Rack::Attack middleware once" do
    assert_equal 1, Rails.application.middleware.count { |middleware| middleware.klass == Rack::Attack }
  end

  test "the gemspec lists its files from any folder and without git" do
    files = gemspec_files_without_git

    assert_includes files, "lib/robot_bouncer/engine.rb"
    assert_includes files, "README.md"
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
