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

  test "probes are refused however they are written" do
    [
      "/files/..%2fsecrets", "/files/..%5csecrets", "/files/..\\secrets", "/files/.%2e/x", "/files/..", "/files/%2e%2e",
      "/..;/manager", "/..;a=b/manager", "/....//secrets", "/....%2F%2Fsecrets", "/..%252f..%252fsecrets",
      "/..%c0%afsecrets", "/..%c1%9csecrets", "/..%00/secrets", "/..%0d/x", "/..%20/x", "/..%3f/x",
      "/%2eenv", "/%2Egit/config", "/index%2ephp", "/index.php%2Fusers", "/wp%2Dadmin", "/etc%2Fpasswd", "/etc/passwd%00.jpg", "/etc/passwd.bak",
      "/.git-credentials", "/.gitignore", "/id_rsa.pub", "/id_rsa.bak", "/wp-login.php"
    ].each do |path|
      Rack::Attack.cache.store.clear

      assert_equal "fail2ban scanners", refused_by(path), path
    end
  end

  test "bad bytes do not raise, nor hide a probe" do
    [ "/%FF", "/%zz", "/%", "/%00", "/\xFF".b, "/caf\u00E9", "/caf%C3%A9", "/caf\u00E9%FF" ].each do |path|
      Rack::Attack.cache.store.clear

      assert_nil refused_by(path), path.inspect
      assert_nil refused_by("/", query: path), path.inspect
      assert_equal "fail2ban scanners", refused_by("#{path}/.env"), path.inspect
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

  test "pages that only look like probes are let through" do
    %w[
      /photo..jpg /uploads/a...b.pdf /wait... /pmarket /wp-admin-guide /phpmyadmin-tips /server-status-page
      /id_rsa-explained /..notes /learn.php-basics /100%25..50%25 /a+b
    ].each do |path|
      5.times { assert_nil refused_by(path), path }
    end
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
