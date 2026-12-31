# robot_bouncer

A Rails engine for sharing protection against bots between apps: checks for public forms, and
[Rack::Attack](https://github.com/rack/rack-attack) rules.

**It is at an early stage.** It has the Rack::Attack rules, but no form check yet. Loading it adds the
Rack::Attack middleware to the app and nothing else: each rule is off until the app calls it.

It needs Ruby 4.0 and Rails 8.1, or later.

## Setup

Add the gem to the `Gemfile`:

```ruby
gem "robot_bouncer", github: "simaob/robot_bouncer", tag: "v0.1.0"
```

Then call the rules the app needs, and only those, in `config/initializers/rack_attack.rb`:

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

## Rules

A refused request never reaches the app. A limit answers 429, and a block answers 403. Periods follow the
clock: 10 minutes means from 10:00 to 10:10, not the last 10 minutes.

| Method | Refuses, by default | Risk to real users |
|---|---|---|
| `limit_requests` | More than 600 requests, or 60 posts, in 10 minutes from one address | People on one network share an address, so a busy office or a conference can reach it. So can pages that make many requests, or post in the background. |
| `limit_sign_ins` | More than 40 sign-in attempts in 10 minutes from one address, or 10 for one email from one address | A large office signing in at once can reach the 40. Successful sign-ins count too. |
| `block_scanners` | Paths that look for secrets, PHP or WordPress, or try to leave their folder, or `/etc/passwd` in the query. 3 in 10 minutes ban the address for an hour | It matches text anywhere in the path: `..` in `photo..jpg`, or `/pma` in `/pmarket`. Three such requests ban everyone at that address. |
| `block_payloads` | Text used in attacks on JavaScript servers, such as `__proto__` or `child_process`, in the path, query or a body under 8,000 bytes. 2 in 10 minutes ban the address for an hour | It refuses people writing about code. Don't use it where people post articles, comments or code, or where other services post feeds. |

Before turning on `block_scanners`, check the app's routes, uploaded file names and production log for paths it
would match.

### `limit_requests`

```ruby
RobotBouncer::Rules.limit_requests per_address: 600, posts_per_address: 60, period: 10.minutes
```

`except:` takes a lambda that gets the request. Those it returns true for count towards neither limit.
Files the web server or CDN serves before the request reaches Rack::Attack don't count.

### `limit_sign_ins`

```ruby
RobotBouncer::Rules.limit_sign_ins path: "/users/sign_in", per_address: 40, per_address_and_email: 10, period: 10.minutes
```

For apps that use [Devise](https://github.com/heartcombo/devise). It counts posts to `path`, and reads the email
from `user[email]`, ignoring case and surrounding spaces as Devise does by default. An app with a sessions
controller of its own is better served by Rails' `rate_limit`.

There is no limit per email alone, as it would let a stranger lock someone out. Emails are digested before they
reach the cache.

### `block_scanners` and `block_payloads`

```ruby
RobotBouncer::Rules.block_scanners maxretry: 3, findtime: 10.minutes, bantime: 60.minutes
RobotBouncer::Rules.block_payloads maxretry: 2, findtime: 10.minutes, bantime: 60.minutes
```

The options are those of Rack::Attack's `Fail2Ban`. Each matching request is refused, from the first. After
`maxretry` of them within `findtime`, every request from the address is refused for `bantime`.

### `log_refusals`

Writes a warning to the Rails log for each refused request, including those by the app's own rules:

```
Rack::Attack blocklist fail2ban scanners ip=203.0.113.5 GET /.env ua=curl/8.0
```

It holds the visitor's address and browser, which may be personal data. It leaves out the query and the body.

## Unbanning an address

The log line says which rule refused it. In the production console, with the same `findtime` as the rule:

```ruby
Rack::Attack::Fail2Ban.reset("scanners-203.0.113.5", findtime: 10.minutes)
Rack::Attack::Fail2Ban.reset("payloads-203.0.113.5", findtime: 10.minutes)
```

This works only with a cache store that the console shares with the app. With `:memory_store`, restart the app.

## Development

```bash
bundle install
bin/rails test                                 # all the tests
bin/rails test test/integration/boot_test.rb   # one file
bin/rubocop
bin/bundler-audit --update
```

The tests run against a small Rails app in `test/dummy`. It has no database, and boots without importmap-rails
when `WITHOUT_IMPORTMAP` is set.

## Licence

[MIT](LICENSE.md)
