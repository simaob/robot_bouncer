# Changelog

## 0.3.0

- `block_scanners` matches whole parts of the path between slashes, so `/photo..jpg` and `/pmarket` are no longer
  refused. It also sees through percent-encoding and backslashes, as in `/%2eenv` and `/files/..%5csecrets`.
  Names with something added, such as `/wp-admin.zip` or `/phpmyadmin2/`, are no longer refused.
- `block_payloads` finds percent-encoded text too, such as `%5F%5Fproto%5F%5F`.
- Neither rule raises an error on a path with invalid bytes.
- Add `RobotBouncer.require_script`, true by default. When it is false, forms with the bot check work without
  JavaScript.

## 0.2.0

- Add a bot check for public forms: `RobotBouncer::BotCheck`, the `robot_bouncer/bot_check` partial with its Stimulus
  controller and stylesheet, and text in English and Portuguese. A form is checked only if the app renders the partial
  and asks for the result.
- Add its settings: `RobotBouncer.support_email`, `minimum_fill_time` and `verifier_name`.
- Add `RobotBouncer::TestHelper`, for apps' own tests.
- In apps with importmap-rails and Propshaft, pin `controllers/bot_check_controller`.
- Add `pt` to the available locales of apps that don't set them.

## 0.1.0

- Add Rack::Attack rules, each off until the app calls it: `limit_requests`, `limit_sign_ins`, `block_scanners`,
  `block_payloads` and `log_refusals`, in `RobotBouncer::Rules`.

## 0.0.1

- Add the empty Rails engine, its test app and CI.
