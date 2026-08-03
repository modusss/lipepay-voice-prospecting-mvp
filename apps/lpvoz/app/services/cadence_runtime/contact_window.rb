module CadenceRuntime
  class ContactWindow
    DEFAULT_CONFIGURATION = {
      "start_hour" => 8,
      "end_hour" => 18,
      "weekdays" => [ 1, 2, 3, 4, 5 ]
    }.freeze

    def self.next_allowed_at(time, configuration: {})
      settings = DEFAULT_CONFIGURATION.merge(configuration.to_h.stringify_keys)
      candidate = time.in_time_zone
      start_hour = settings.fetch("start_hour").to_i
      end_hour = settings.fetch("end_hour").to_i
      weekdays = settings.fetch("weekdays").map(&:to_i)

      14.times do
        if candidate.wday.in?(weekdays)
          opening = candidate.change(hour: start_hour, min: 0, sec: 0)
          closing = candidate.change(hour: end_hour, min: 0, sec: 0)
          return opening if candidate < opening
          return candidate if candidate < closing
        end

        candidate = (candidate + 1.day).change(hour: start_hour, min: 0, sec: 0)
      end

      raise ArgumentError, "Contact window does not contain an allowed day"
    end
  end
end
