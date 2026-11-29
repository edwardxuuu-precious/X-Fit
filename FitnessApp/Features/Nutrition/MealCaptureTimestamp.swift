import Foundation

/// Parses only the system camera's original metadata, never a library image or callback clock.
enum MealCaptureTimestamp {
    static func read(metadata: [String: Any], sessionZone: TimeZone,
                     openedAt: Date, acceptedAt: Date) -> Date? {
        guard acceptedAt >= openedAt,
              let exif = metadata["{Exif}"] as? [String: Any],
              let raw = exif["DateTimeOriginal"] as? String,
              raw.range(of: #"^\d{4}:\d{2}:\d{2} \d{2}:\d{2}:\d{2}$"#, options: .regularExpression) != nil else { return nil }
        let zone: TimeZone
        let explicitOffset = exif["OffsetTimeOriginal"] as? String
        if let offset = explicitOffset {
            guard offset.range(of: #"^[+-](?:0\d|1[0-4]):[0-5]\d$"#, options: .regularExpression) != nil else { return nil }
            let hours = Int(offset.dropFirst().prefix(2))!
            let minutes = Int(offset.suffix(2))!
            guard hours < 14 || minutes == 0,
                  let fixed = TimeZone(secondsFromGMT: (offset.first == "-" ? -1 : 1) * (hours * 3600 + minutes * 60)) else { return nil }
            zone = fixed
        } else { zone = sessionZone }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = zone
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        formatter.isLenient = false
        guard let date = formatter.date(from: raw), formatter.string(from: date) == raw,
              date.timeIntervalSince1970 >= floor(openedAt.timeIntervalSince1970), date <= acceptedAt else { return nil }
        if explicitOffset == nil {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = zone
            let components = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
            let start = calendar.startOfDay(for: date).addingTimeInterval(-1)
            guard let first = calendar.nextDate(after: start, matching: components, matchingPolicy: .strict, repeatedTimePolicy: .first),
                  let last = calendar.nextDate(after: start, matching: components, matchingPolicy: .strict, repeatedTimePolicy: .last),
                  first == last, first == date else { return nil }
        }
        return date
    }
}
