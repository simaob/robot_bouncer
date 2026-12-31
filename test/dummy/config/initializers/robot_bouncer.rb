if ENV["WITHOUT_SCRIPT"]
  RobotBouncer.require_script = false
else
  RobotBouncer.support_email = "support@example.com"
end
