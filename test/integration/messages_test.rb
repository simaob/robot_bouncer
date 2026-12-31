require "test_helper"

# The README's example.
class MessagesTest < ActionDispatch::IntegrationTest
  include BouncerSettings, RobotBouncer::TestHelper

  test "a person's message is sent" do
    post messages_url, params: { message: { name: "Ana", **bot_check_params } }

    assert_redirected_to root_url
  end

  test "a form opened before the app had the check is shown again with what was typed" do
    freeze_time
    post messages_url, params: { message: { name: "Ana" } }
    assert_refused_as "missing_start"

    token = css_select("input[name='message[started_at]']").first["value"]
    travel RobotBouncer.minimum_fill_time
    post messages_url, params: { message: { name: "Ana", **bot_check_params(started_at: token) } }
    assert_redirected_to root_url
  end

  test "without requiring JavaScript, the form as rendered is sent" do
    RobotBouncer.require_script = false
    freeze_time
    get new_message_url
    fields = css_select("form input[name^=message]").to_h { |field| [ field["name"], field["value"] ] }

    travel RobotBouncer.minimum_fill_time
    post messages_url, params: { **fields, "message[name]" => "Ana" }
    assert_redirected_to root_url
  end

  test "a honeypot filled in any shape is caught" do
    [ "spam", [ "spam" ], { x: "spam" }, [ { x: "spam" } ] ].each do |website|
      post messages_url, params: { message: { name: "Ana", website: website, **bot_check_params } }

      assert_refused_as "honeypot"
    end
  end

  test "start times in other shapes are refused" do
    token = signed_started_at

    { [ token ] => "missing_start", { x: token } => "missing_start" }.each do |started_at, failure|
      post messages_url, params: { message: { name: "Ana", started_at: started_at, started_at_copy: started_at } }
      assert_refused_as failure
    end

    post messages_url, params: { message: { name: "Ana", started_at: token, started_at_copy: [ token ] } }
    assert_refused_as "no_script"
  end

  test "a post without a message is a bad request" do
    [ {}, { message: "" }, { message: "spam" }, { message: [ "spam" ] }, { message: [ { name: "Ana" } ] } ].each do |params|
      post messages_url, params: params

      assert_response :bad_request, params.inspect
    end
  end

  private
    def assert_refused_as(failure)
      assert_response :unprocessable_content
      assert_select "#failure", failure
      assert_select "input[name=?][value=Ana]", "message[name]"
    end
end
