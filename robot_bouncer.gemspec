require_relative "lib/robot_bouncer/version"

Gem::Specification.new do |spec|
  spec.name = "robot_bouncer"
  spec.version = RobotBouncer::VERSION
  spec.authors = [ "Simão Belchior" ]
  spec.license = "MIT"
  spec.homepage = "https://github.com/simaob/robot_bouncer"
  spec.summary = "Bot checks for forms and Rack::Attack rules for Rails apps"
  spec.description = "A Rails engine for sharing bot checks for public forms, and Rack::Attack rules, between apps."

  spec.metadata["source_code_uri"] = spec.homepage
  spec.metadata["changelog_uri"] = "#{spec.homepage}/blob/main/CHANGELOG.md"
  spec.metadata["rubygems_mfa_required"] = "true"

  # Bundler reads this file wherever the gem is installed from git, and git may be missing there.
  spec.files = Dir[
    "{app,config,lib}/**/*",
    "CHANGELOG.md",
    "LICENSE.md",
    "README.md",
    base: __dir__
  ].select { |path| File.file?(File.join(__dir__, path)) }

  spec.required_ruby_version = ">= 4.0"

  spec.add_dependency "rack-attack", "~> 6.8"
  spec.add_dependency "rails", ">= 8.1"
end
