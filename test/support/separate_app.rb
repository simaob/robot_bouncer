require "open3"

# A Rails app boots only once per process, so a test that needs it set up differently boots its own.
module SeparateApp
  private
    def page_from_separate_app(path, environment)
      script = File.expand_path("print_page.rb", __dir__)
      output, errors, status = Open3.capture3({ "RAILS_ENV" => "test", **environment }, RbConfig.ruby, script, path)

      assert status.success?, errors
      JSON.parse(output)
    end
end
