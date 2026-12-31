# robot_bouncer

A Rails engine for sharing protection against bots between apps: checks for public forms, and
[Rack::Attack](https://github.com/rack/rack-attack) rules.

**It is at an early stage and protects nothing yet.** For now it is an empty engine that loads Rack::Attack,
which adds its middleware to the app. It has no rules and no form check.

It needs Ruby 4.0 and Rails 8.1, or later.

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
