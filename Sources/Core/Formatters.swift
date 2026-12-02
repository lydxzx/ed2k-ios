import Foundation

enum Fmt {
    static func bytes(_ value: Int64) -> String {
        let number = Double(max(0, value))
        if number >= 1_073_741_824 {
            return String(format: "%.2f GB", number / 1_073_741_824)
        }
        if number >= 1_048_576 {
            return String(format: "%.1f MB", number / 1_048_576)
        }
        if number >= 1_024 {
            return String(format: "%.0f KB", number / 1_024)
        }
        return "\(value) B"
    }

    static func speed(_ value: Double) -> String {
        guard value.isFinite, value > 0 else { return "0 KB/s" }
        if value >= 1_048_576 {
            return String(format: "%.1f MB/s", value / 1_048_576)
        }
        return "\(Int(value / 1_024)) KB/s"
    }

    static func percent(_ value: Double) -> String {
        String(format: "%.1f%%", value)
    }

    static func clock(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "00:00" }
        let total = Int(seconds)
        let hours = total / 3_600
        let minutes = (total % 3_600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%02d:%02d", minutes, secs)
    }

    static func date(_ epoch: Int64) -> String {
        let date = Date(timeIntervalSince1970: TimeInterval(epoch))
        return dateFormatter.string(from: date)
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "MM-dd HH:mm"
        return formatter
    }()
}
