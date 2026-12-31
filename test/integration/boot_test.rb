require "test_helper"

class BootTest < ActionDispatch::IntegrationTest
  include SeparateApp

  test "boots with importmap" do
    get root_url

    assert_response :success
    assert_select "h1", "Dummy app"
    assert_select "script[type=importmap]", /application/
  end

  test "the importmap has the bot check's controller, and the app serves it" do
    get root_url
    imports = JSON.parse(css_select("script[type=importmap]").text)["imports"]
    get imports.fetch("controllers/bot_check_controller")

    assert_response :success
    assert_includes response.body, "startedAtCopyTarget"
  end

  test "boots without importmap" do
    page = page_from_separate_app("/", { "WITHOUT_IMPORTMAP" => "1" })

    assert_equal 200, page["status"]
    assert_includes page["body"], "Dummy app"
    assert_not_includes page["body"], "importmap"
    assert_empty page["importmap_files"]
  end

  # Sprockets raises on every page whose importmap has a file it wasn't told to compile.
  test "nothing is pinned without Propshaft" do
    page = page_from_separate_app("/", { "WITHOUT_PROPSHAFT" => "1" })

    assert_equal 200, page["status"]
    assert_includes page["body"], "@hotwired/stimulus"
    assert_not_includes page["body"], "bot_check_controller"
  end
end
