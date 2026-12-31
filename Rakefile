require "bundler/setup"
require "rake/testtask"

Rake::TestTask.new do |task|
  task.libs << "test"
  task.test_files = FileList["test/**/*_test.rb"].exclude("test/system/**/*")
end

task default: :test
