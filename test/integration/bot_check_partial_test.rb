require "test_helper"

class BotCheckPartialTest < ActionView::TestCase
  include BouncerSettings, SeparateApp

  test "the fields go inside the scope" do
    render_partial scope: :message, token: "signed"

    assert_select ".h0neyp0t-field[aria-hidden=true] input[type=text][name=?]", "message[website]", count: 1 do |(field)|
      assert_nil field["value"]
      assert_equal "-1", field["tabindex"]
      assert_equal "off", field["autocomplete"]
    end
    assert_select ".h0neyp0t-field label[for=message_website]", "Website"
    assert_select "[data-controller=bot-check]" do
      assert_select "input[type=hidden][name=?][value=signed][data-bot-check-target=startedAt]", "message[started_at]"
      assert_select "input[type=hidden][name=?][data-bot-check-target=startedAtCopy]:not([value])", "message[started_at_copy]"
    end
  end

  test "the fields go at the top level without a scope" do
    [ { token: "signed" }, { token: "signed", scope: nil } ].each do |locals|
      assert_equal %w[ website started_at started_at_copy ], fragment(**locals).css("input").pluck("name")
    end
  end

  test "people without JavaScript are told what to do" do
    render_partial token: "signed"

    assert_select "noscript p[class=?]", "alert alert-warning", /\AThis form needs JavaScript\./ do
      assert_select "a[href=?]", "mailto:support@example.com", "support@example.com"
    end
  end

  test "the notice in Portuguese" do
    I18n.with_locale(:pt) { render_partial token: "signed" }

    assert_select "noscript p", /\AEste formulário precisa de JavaScript\..* escreva para support@example\.com\.\z/
  end

  test "the notice takes the app's classes" do
    render_partial token: "signed", notice_class: "warning"

    assert_select "noscript p[class=warning]"
  end

  test "a missing support email says how to set it" do
    [ nil, "" ].each do |email|
      RobotBouncer.support_email = email
      error = assert_raises(ActionView::Template::Error) { fragment(token: "signed") }

      assert_kind_of RobotBouncer::MissingSupportEmail, error.cause
      assert_match "Set RobotBouncer.support_email in config/initializers/robot_bouncer.rb", error.message
    end
  end

  test "without requiring JavaScript, only the honeypot and the start time are left" do
    RobotBouncer.require_script = false
    RobotBouncer.support_email = nil
    render_partial scope: :message, token: "signed"

    assert_equal %w[ message[website] message[started_at] ], css_select("input").pluck("name")
    assert_select ".h0neyp0t-field input[name=?]", "message[website]"
    assert_select "input[type=hidden][name=?][value=signed]", "message[started_at]"
    assert_select "noscript, [data-controller], [data-bot-check-target]", count: 0
  end

  test "without requiring JavaScript, the form renders in an app without importmap or a support email" do
    page = page_from_separate_app("/messages/new", { "WITHOUT_IMPORTMAP" => "1", "WITHOUT_SCRIPT" => "1" })

    assert_equal 200, page["status"]
    assert_includes page["body"], "message[started_at]"
    assert_not_includes page["body"], "started_at_copy"
    assert_not_includes page["body"], "<script"
  end

  test "the app can replace the partial and the text" do
    page = page_from_separate_app("/messages/new", { "WITH_OVERRIDES" => "1" })
    notice = Nokogiri::HTML(page["body"]).at_css(".app-partial")

    assert_equal 200, page["status"]
    assert_equal "The app's own words, support@example.com.", notice.text
    assert_not_includes page["body"], "h0neyp0t-field"
  end

  private
    def render_partial(**locals)
      render partial: "robot_bouncer/bot_check", locals: locals
    end

    def fragment(**locals)
      Nokogiri::HTML.fragment(view.render("robot_bouncer/bot_check", **locals))
    end
end
