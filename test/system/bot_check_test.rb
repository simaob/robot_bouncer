require "application_system_test_case"

class BotCheckSystemTest < ApplicationSystemTestCase
  include BouncerSettings

  teardown do
    run_scripts true
    Rails.configuration.x.morphing = false
  end

  test "a person's message is sent" do
    visit new_message_path

    assert_message_sent
  end

  test "a person's message is sent after a Turbo visit" do
    visit root_path
    execute_script "window.keptByTurbo = true"
    click_link "Write to us"
    assert_selector "h1", text: "New message"
    assert evaluate_script("window.keptByTurbo")

    assert_message_sent
  end

  test "a quick post is refused, and passes when sent again later" do
    RobotBouncer.minimum_fill_time = 1.hour
    visit new_message_path
    assert_start_time_copied
    token = start_time
    click_button "Send"
    assert_selector "#failure", text: "too_fast"

    assert_start_time_copied
    assert_equal token, start_time

    RobotBouncer.minimum_fill_time = 0
    click_button "Send"
    assert_text "Message sent"
  end

  test "a person's message is sent after the page is refreshed by morphing" do
    Rails.configuration.x.morphing = true
    visit new_message_path
    assert_start_time_copied
    token = start_time
    assert_morphs { execute_script "Turbo.visit(location.href, { action: 'replace' })" }
    assert_not_equal token, start_time

    assert_message_sent
  end

  test "a person's message is sent after two refusals shown by morphing" do
    Rails.configuration.x.morphing = true
    RobotBouncer.minimum_fill_time = 1.hour
    visit new_message_path
    click_button "Send"
    assert_selector "#failure", text: "too_fast"
    assert_start_time_copied
    assert_morphs { click_button "Send" }
    assert_selector "#failure", text: "too_fast"

    RobotBouncer.minimum_fill_time = 0
    assert_message_sent
  end

  test "a post without JavaScript is refused, after saying so" do
    RobotBouncer.minimum_fill_time = 0
    run_scripts false
    visit new_message_path
    assert_text "This form needs JavaScript"
    click_button "Send"

    assert_selector "#failure", text: "no_script"
  end

  test "a post without JavaScript is sent when the app doesn't require it" do
    RobotBouncer.minimum_fill_time = 0
    RobotBouncer.require_script = false
    run_scripts false
    visit new_message_path
    assert_no_text "This form needs JavaScript"
    click_button "Send"

    assert_text "Message sent"
  end

  test "the honeypot is off screen and out of the tab order" do
    visit new_message_path
    right_edge = evaluate_script("document.querySelector('.h0neyp0t-field').getBoundingClientRect().right")
    assert_operator right_edge, :<, 0

    fill_in "Name", with: "Ana"
    send_keys :tab
    assert_equal "Send", evaluate_script("document.activeElement.value")
    send_keys [ :shift, :tab ]
    assert_equal "message[name]", evaluate_script("document.activeElement.name")
  end

  private
    def assert_message_sent
      assert_no_text "This form needs JavaScript"
      assert_start_time_copied
      fill_in "Name", with: "Ana"
      sleep RobotBouncer.minimum_fill_time
      click_button "Send"

      assert_text "Message sent"
    end

    # Morphing keeps the element, so Stimulus doesn't connect again.
    def assert_morphs
      execute_script <<~JS
        window.checkBefore = document.querySelector("[data-controller=bot-check]")
        addEventListener("turbo:render", (event) => window.renderedBy = event.detail.renderMethod, { once: true })
      JS
      yield
      page.document.synchronize { raise Capybara::ExpectationNotMet unless evaluate_script("window.renderedBy") }

      assert_equal "morph", evaluate_script("window.renderedBy")
      assert evaluate_script("window.checkBefore === document.querySelector('[data-controller=bot-check]')")
    end

    def assert_start_time_copied
      assert_predicate start_time, :present?
      assert_field "message[started_at_copy]", type: :hidden, with: start_time
    end

    def start_time
      find_field("message[started_at]", type: :hidden).value
    end

    def run_scripts(enabled)
      page.driver.browser.execute_cdp("Emulation.setScriptExecutionDisabled", value: !enabled)
    end
end
