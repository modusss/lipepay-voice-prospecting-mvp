require "test_helper"

class CadenceRuntime::ContactWindowTest < ActiveSupport::TestCase
  test "moves an out of hours retry to the next configured weekday" do
    friday_evening = Time.zone.local(2026, 8, 7, 19, 15)
    configuration = { "start_hour" => 8, "end_hour" => 18, "weekdays" => [ 1, 2, 3, 4, 5 ] }

    next_time = CadenceRuntime::ContactWindow.next_allowed_at(friday_evening, configuration:)

    assert_equal Time.zone.local(2026, 8, 10, 8, 0), next_time
  end
end
