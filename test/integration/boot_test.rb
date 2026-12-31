require "test_helper"
require "open3"

class BootTest < ActionDispatch::IntegrationTest
  test "boots with importmap" do
    get root_url

    assert_response :success
    assert_select "h1", "Dummy app"
    assert_select "script[type=importmap]", /application/
  end

  # A Rails app boots only once per process, so this one gets its own.
  test "boots without importmap" do
    page = boot_without_importmap

    assert_equal 200, page["status"]
    assert_includes page["body"], "Dummy app"
    assert_not_includes page["body"], "importmap"
    assert_empty page["importmap_files"]
  end

  private
    def boot_without_importmap
      environment = { "RAILS_ENV" => "test", "WITHOUT_IMPORTMAP" => "1" }
      script = File.expand_path("../support/print_page.rb", __dir__)
      output, errors, status = Open3.capture3(environment, RbConfig.ruby, script)

      assert status.success?, errors
      JSON.parse(output)
    end
end
