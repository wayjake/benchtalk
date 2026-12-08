import Foundation

// Lenient decoding, as docs/api/v1/README.md asks: the server adds fields and
// enum values within v1 without warning, so nothing new may fail a response.

/// A string enum that decodes any value it doesn't know as `.unknown`.
nonisolated protocol UnknownCaseDecodable: RawRepresentable, Decodable, Sendable where RawValue == String {
    static var unknown: Self { get }
}

nonisolated extension UnknownCaseDecodable {
    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = Self(rawValue: raw) ?? .unknown
    }
}

/// Coding keys for any string, to read a JSON object whose keys aren't known
/// in advance (the feature list).
nonisolated struct AnyKey: CodingKey {
    let stringValue: String
    var intValue: Int? { nil }
    init(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { nil }
}

nonisolated extension JSONDecoder {
    /// The decoder every API response goes through.
    static var api: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            if let date = APIDate.parse(text) { return date }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not a date: \(text)")
        }
        return decoder
    }
}

nonisolated enum APIDate {
    /// The server sends instants three ways: ISO 8601 with milliseconds
    /// (`expiresAt`), without them, and SQLite's "2026-12-07 21:23:25" in UTC
    /// (`blockedAt`). Calendar days ("2026-12-31", like `guestUntil`) aren't
    /// instants and stay strings in the models.
    static func parse(_ text: String) -> Date? {
        if let date = try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) { return date }
        if let date = try? Date(text, strategy: Date.ISO8601FormatStyle()) { return date }
        if let date = try? Date(text.replacingOccurrences(of: " ", with: "T") + "Z", strategy: Date.ISO8601FormatStyle()) { return date }
        return nil
    }

    /// A calendar day, "2026-12-31", as midnight where the phone is. Read as
    /// an instant it would be midnight UTC, the day before in the Americas.
    static func day(_ text: String, calendar: Calendar = .current) -> Date? {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }
}
