require "test_helper"

class RobotBouncer::BlockScannersTest < ActiveSupport::TestCase
  include RackAttackState

  setup { RobotBouncer::Rules.block_scanners }

  test "probes are refused from the first" do
    %w[
      /.env /app/.env /.env/local /production.env /.ENV
      /.git/config /.svn/entries /.hg/store /.DS_Store /.ssh/config /id_rsa
      /wp-admin/ /blog/wp-login /phpMyAdmin/index /pma/ /server-status
      /index.php /INDEX.PHP /index.php/users
      /../secrets /files/%2e%2e/secrets /files/%2E%2E%2Fsecrets /etc/passwd
    ].each do |path|
      Rack::Attack.cache.store.clear

      assert_equal "fail2ban scanners", refused_by(path), path
    end
  end

  test "a password file asked for in the query is refused, encoded or not" do
    %w[ file=/etc/passwd file=%2Fetc%2Fpasswd ].each do |query|
      Rack::Attack.cache.store.clear

      assert_equal "fail2ban scanners", refused_by("/", query: query), query
    end
  end

  test "ordinary pages are let through" do
    %w[ / /users/sign_in /environment /.env.example /.well-known/security.txt /photo.jpg /phpinfo ].each do |path|
      5.times { assert_nil refused_by(path), path }
    end

    5.times { assert_nil refused_by("/", query: "file=../notes.php") }
  end

  test "two probes ban nobody" do
    2.times { refused_by("/.env") }

    assert_nil refused_by("/")
  end

  test "three probes ban the address from every page for an hour" do
    3.times { refused_by("/.env") }

    assert_equal "fail2ban scanners", refused_by("/")
    assert_nil refused_by("/", address: "203.0.113.6")

    travel 59.minutes
    assert_equal "fail2ban scanners", refused_by("/")

    travel 1.minute
    assert_nil refused_by("/")
  end

  test "probes in separate periods do not add up" do
    2.times { refused_by("/.env") }
    travel 10.minutes
    2.times { refused_by("/.env") }

    assert_nil refused_by("/")
  end

  test "an address can be unbanned" do
    3.times { refused_by("/.env") }
    Rack::Attack::Fail2Ban.reset("scanners-203.0.113.5", findtime: 10.minutes)

    assert_nil refused_by("/")
    2.times { refused_by("/.env") }
    assert_nil refused_by("/")
  end

  test "custom limits" do
    Rack::Attack.clear_configuration
    RobotBouncer::Rules.block_scanners maxretry: 2, findtime: 1.minute, bantime: 5.minutes

    refused_by("/.env")
    travel 1.minute
    refused_by("/.env")
    assert_nil refused_by("/")

    refused_by("/.env")
    assert_equal "fail2ban scanners", refused_by("/")

    travel 5.minutes
    assert_nil refused_by("/")
  end
end
