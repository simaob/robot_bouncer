# robot_bouncer

A Rails engine for sharing protection against bots between apps: checks for public forms, and
[Rack::Attack](https://github.com/rack/rack-attack) rules.

**It is at an early stage.** Each rule is off until the app calls it, and a form is checked only when the app asks.
Loading the gem does add three things to the app:

- the Rack::Attack middleware
- the pin `controllers/bot_check_controller`, if it uses importmap-rails and Propshaft
- `pt` to `I18n.available_locales`, if it doesn't set them itself, as the gem's text is in English and Portuguese.
  To avoid it, set `config.i18n.available_locales`

It needs Ruby 4.0 and Rails 8.1, or later.

## Setup

Add the gem to the `Gemfile`:

```ruby
gem "robot_bouncer", github: "simaob/robot_bouncer", tag: "v0.3.0"
```

Then set up the [bot check](#bot-check), the rules, or both.

## Bot check

A check for public forms, such as contact and sign-up. It refuses a form when:

| `failure` | What happened |
|---|---|
| `:honeypot` | A field that people can't see was filled in |
| `:missing_start` | The signed time the form was opened is missing or forged |
| `:too_fast` | It was sent less than 3 seconds after it was opened |
| `:no_script` | The browser didn't run the JavaScript that copies that time to a second field |

**Forms with the check need JavaScript**, unless the app [turns that off](#forms-that-work-without-javascript).
People without it see a notice with an email address to write to, and what they send is refused.

It needs importmap-rails, stimulus-rails and Propshaft (it doesn't work with Sprockets, though the rules do), with the `controllers/index.js` that Rails generates. Its
`eagerLoadControllersFrom("controllers", application)` registers the gem's controller as `bot-check`. With
`require_script` off, it needs only Propshaft.

### Setting it up

Say where people without JavaScript can write to, in `config/initializers/robot_bouncer.rb`. Forms raise an error
without it, unless `require_script` is off:

```ruby
RobotBouncer.support_email = "support@example.com"
```

Link the stylesheet in the `<head>` of the pages with the form. `stylesheet_link_tag :app` doesn't include it:

```erb
<%= stylesheet_link_tag "robot_bouncer" %>
```

**If the link is forgotten, people see an empty "Website" field, and whoever fills it in is refused as a bot.** A
[test](#testing-forms-that-use-it) can catch that.

Render the fields inside the form:

```erb
<%= form_with model: @message do |form| %>
  ...
  <%= render "robot_bouncer/bot_check", scope: :message, token: @started_at_token %>
  <%= form.submit %>
<% end %>
```

| Local | |
|---|---|
| `token` | Required. The signed time the form was opened |
| `scope` | The form's scope, so `:message` gives `message[website]`. Without it the fields are `website`, `started_at` and `started_at_copy`. The form can't have fields of its own with these names |
| `notice_class` | CSS classes for the notice. Bootstrap's `alert alert-warning` by default |

Then check the form in the controller:

```ruby
class MessagesController < ApplicationController
  def new
    @message = Message.new
    @started_at_token = RobotBouncer::BotCheck.started_at_token
  end

  def create
    @message = Message.new(message_params)

    if failure = bot_check.failure
      Rails.logger.info "Message stopped by the bot check: #{failure}"
      @message.errors.add(:base, "We couldn't send your message. Please try again.")
      show_form_again
    elsif @message.save
      redirect_to root_url, notice: "Message sent"
    else
      show_form_again
    end
  end

  private
    def bot_check
      # Read as they come: a missing or malformed field is the check's to refuse.
      @bot_check ||= begin
        fields = params.expect(message: {})
        RobotBouncer::BotCheck.new(website: fields[:website], started_at: fields[:started_at],
          started_at_copy: fields[:started_at_copy])
      end
    end

    # Keeps the time the form was first opened, so that a quick correction isn't refused.
    def show_form_again
      @started_at_token = bot_check.started_at_token
      render :new, status: :unprocessable_content
    end

    def message_params
      params.expect(message: [ :name, :email, :body ])
    end
end
```

The app decides what a refusal does. Saying so, as here, lets a person caught by mistake try again. Pretending it
worked tells a bot nothing, but that person never finds out. Anyone with the form open when the app first adds the
check is refused too, as `:missing_start`, and can send it again from the form shown.

### Settings

```ruby
RobotBouncer.minimum_fill_time = 3.seconds
RobotBouncer.verifier_name = :bot_check_started_at
RobotBouncer.require_script = true
```

`minimum_fill_time` takes a duration or a number of seconds, and 0 turns that part of the check off.

`verifier_name` is the name the start time is signed under. Changing it, or `secret_key_base`, refuses the forms
people have open at that moment.

#### Forms that work without JavaScript

```ruby
RobotBouncer.require_script = false
```

The form then has no notice and no `started_at_copy` field, and is never refused as `:no_script`. It needs no
`support_email`, but still needs the stylesheet. The controller can stay the same.

**It costs protection.** Bots that don't run JavaScript get through if they wait 3 seconds and leave the hidden field
empty.

Turning it back on refuses the forms people have open at that moment, as they have no `started_at_copy`.

### Changing the text or the fields

The gem has the notice in `en` and `pt`. To reword it, or to add a language, set it in the app's own locale files:

```yaml
en:
  robot_bouncer:
    bot_check:
      no_script_html: Please turn on JavaScript, or write to %{email}.
```

To replace the fields altogether, copy the
[partial](app/views/robot_bouncer/_bot_check.html.erb) to `app/views/robot_bouncer/_bot_check.html.erb` in the app.
Keep the field names, the `h0neyp0t-field` class and the `data-` attributes. The app's own
partial replaces the gem's whether `require_script` is on or off.

### What it doesn't stop

It stops simple bots, which are most of them. It doesn't stop:

- a bot that drives a real browser at a person's pace, or is written for this check
- with `require_script` off, a bot without JavaScript that waits 3 seconds and leaves the hidden field empty
- the same start time being sent many times: it never expires and works for any form in the app
- people paid to fill in forms
- a real form filled with someone else's email address

Limit how often one address can post the form too, with Rails' `rate_limit` or a Rack::Attack rule.

### Testing forms that use it

```ruby
require "robot_bouncer/test_helper"

class MessagesControllerTest < ActionDispatch::IntegrationTest
  include RobotBouncer::TestHelper

  test "a message is sent" do
    post messages_url, params: { message: { name: "Ana", **bot_check_params } }
    assert_redirected_to root_url
  end

  test "a message sent too fast is refused" do
    post messages_url, params: { message: { name: "Ana", **bot_check_params(started_at: signed_started_at(1.second.ago)) } }
    assert_response :unprocessable_content
  end
end
```

`bot_check_params` is what the browser sends for a form opened a minute ago. `signed_started_at` signs any other
time. A system test must wait out the minimum time, or set `RobotBouncer.minimum_fill_time = 0`. It can also check
that the stylesheet is linked:

```ruby
test "the honeypot is off screen" do
  visit new_message_path
  assert_operator evaluate_script("document.querySelector('.h0neyp0t-field').getBoundingClientRect().right"), :<, 0
end
```

## Rack::Attack rules

Call the rules the app needs, and only those, in `config/initializers/rack_attack.rb`:

```ruby
# The app's own rules
Rack::Attack.throttle("contacts/ip", limit: 5, period: 10.minutes) do |request|
  request.ip if request.path == "/contacts" && request.post?
end

RobotBouncer::Rules.limit_requests except: ->(request) { request.path == "/page_views" }
RobotBouncer::Rules.limit_sign_ins
RobotBouncer::Rules.block_scanners
RobotBouncer::Rules.block_payloads
RobotBouncer::Rules.log_refusals
```

Rack::Attack checks blocks before limits. It checks limits in the order they are registered and stops at the
first that refuses, so put the app's narrower limits first. Call each method once: calling `log_refusals`
twice logs every refusal twice.

To keep the limits out of the app's own tests, turn Rack::Attack off in `config/environments/test.rb`:

```ruby
config.after_initialize { Rack::Attack.enabled = false }
```

### The cache store

Rack::Attack keeps its counts and bans in `Rails.cache`. **Every process of the app must share that store**,
such as Redis, Memcached, Solid Cache or, on a single server, the file store. With `:memory_store` each process
counts alone, so the limits multiply by the number of processes, and a restart clears counts and bans. With
`:null_store` nothing is ever limited or banned, though each probe is still refused. To use another store:

```ruby
Rack::Attack.cache.store = ActiveSupport::Cache::RedisCacheStore.new(url: ENV["REDIS_URL"])
```

### Behind a CDN or proxy

**Every rule goes by the visitor's address, `request.ip`. Behind a CDN, all visitors can seem to share the
CDN's address, so one scanner could get everybody banned.** Before turning any rule on, check that the
addresses are the visitors' own. Rack::Attack uses Rack's `request.ip`, not Rails' `remote_ip`, so
`config.action_dispatch.trusted_proxies` doesn't change it. To have Rack skip the CDN's own addresses, include
their ranges in `Rack::Request.ip_filter`.

The proxy must also overwrite or drop the `Forwarded` and `X-Forwarded-For` headers that visitors send.
Otherwise a bot can claim a new address for every request, or get someone else's banned. Rack reads `Forwarded`
first, so if the proxy sets only `X-Forwarded-For`, tell Rack to ignore the other:

```ruby
Rack::Request.forwarded_priority = [ :x_forwarded ]
```

### The rules

A refused request never reaches the app. A limit answers 429, and a block answers 403. Periods follow the
clock: 10 minutes means from 10:00 to 10:10, not the last 10 minutes.

| Method | Refuses, by default | Risk to real users |
|---|---|---|
| `limit_requests` | More than 600 requests, or 60 posts, in 10 minutes from one address | People on one network share an address, so a busy office or a conference can reach it. So can pages that make many requests, or post in the background. |
| `limit_sign_ins` | More than 40 sign-in attempts in 10 minutes from one address, or 10 for one email from one address | A large office signing in at once can reach the 40. Successful sign-ins count too. |
| `block_scanners` | Paths that look for secrets, PHP or WordPress, or try to leave their folder, or `/etc/passwd` in the query. 3 in 10 minutes ban the address for an hour | It matches whole parts of the path, between slashes: any that ends in `.php` or `.env`, is named `wp-admin`, `wp-login`, `phpmyadmin`, `pma` or `server-status`, or starts with `.git`, among others. Three such requests, such as for old links to `.php` pages, ban everyone at that address. |
| `block_payloads` | Text used in attacks on JavaScript servers, such as `__proto__` or `child_process`, in the path, query or a body under 8,000 bytes, percent-encoded or not. 2 in 10 minutes ban the address for an hour | It refuses people writing about code. Don't use it where people post articles, comments or code, or where other services post feeds. |

Before turning on `block_scanners`, check the app's routes, uploaded file names and production log for paths it
would match.

#### `limit_requests`

```ruby
RobotBouncer::Rules.limit_requests per_address: 600, posts_per_address: 60, period: 10.minutes
```

`except:` takes a lambda that gets the request. Those it returns true for count towards neither limit.
Files the web server or CDN serves before the request reaches Rack::Attack don't count.

#### `limit_sign_ins`

```ruby
RobotBouncer::Rules.limit_sign_ins path: "/users/sign_in", per_address: 40, per_address_and_email: 10, period: 10.minutes
```

For apps that use [Devise](https://github.com/heartcombo/devise). It counts posts to `path`, and reads the email
from `user[email]`, ignoring case and surrounding spaces as Devise does by default. An app with a sessions
controller of its own is better served by Rails' `rate_limit`.

There is no limit per email alone, as it would let a stranger lock someone out. Emails are digested before they
reach the cache.

#### `block_scanners` and `block_payloads`

```ruby
RobotBouncer::Rules.block_scanners maxretry: 3, findtime: 10.minutes, bantime: 60.minutes
RobotBouncer::Rules.block_payloads maxretry: 2, findtime: 10.minutes, bantime: 60.minutes
```

The options are those of Rack::Attack's `Fail2Ban`. Each matching request is refused, from the first. After
`maxretry` of them within `findtime`, every request from the address is refused for `bantime`.

#### `log_refusals`

Writes a warning to the Rails log for each refused request, including those by the app's own rules:

```
Rack::Attack blocklist fail2ban scanners ip=203.0.113.5 GET /.env ua=curl/8.0
```

It holds the visitor's address and browser, which may be personal data. It leaves out the query and the body.

### Unbanning an address

The log line says which rule refused it. In the production console, with the same `findtime` as the rule:

```ruby
Rack::Attack::Fail2Ban.reset("scanners-203.0.113.5", findtime: 10.minutes)
Rack::Attack::Fail2Ban.reset("payloads-203.0.113.5", findtime: 10.minutes)
```

This works only with a cache store that the console shares with the app. With `:memory_store`, restart the app.

## Development

```bash
bundle install
bin/rails test                                 # all but the Chrome tests
bin/rails test:system                          # the Chrome tests, with HEADED=1 to watch
bin/rails test test/integration/boot_test.rb   # one file
bin/rubocop
bin/bundler-audit --update
```

The tests run against a small Rails app in `test/dummy`. It has no database, and boots without importmap-rails
when `WITHOUT_IMPORTMAP` is set.

## Licence

[MIT](LICENSE.md)
