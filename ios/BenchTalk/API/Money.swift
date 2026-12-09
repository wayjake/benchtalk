import Foundation

/// Money is whole cents (Int), as the API sends it: formatted and read with
/// integer maths only, never Double, the same as app/utils/money.ts.
nonisolated enum Money {
    /// "$1,234.56", "-$5.00"; as formatCents on the web.
    static func format(_ cents: Int) -> String {
        let sign = cents < 0 ? "-" : ""
        let abs = cents.magnitude
        let dollars = String(abs / 100)
        var grouped = ""
        for (index, char) in dollars.reversed().enumerated() {
            if index > 0 && index % 3 == 0 { grouped.append(",") }
            grouped.append(char)
        }
        let fraction = abs % 100
        return "\(sign)$\(String(grouped.reversed())).\(fraction < 10 ? "0" : "")\(fraction)"
    }

    /// Money back shows as "−$12.00" (a true minus sign), as on the web.
    static func signed(_ cents: Int) -> String {
        cents < 0 ? "−\(format(-cents))" : format(cents)
    }

    /// "102.35" for a field or the clipboard; as plainAmount on the web.
    static func plain(_ cents: Int) -> String {
        let sign = cents < 0 ? "-" : ""
        let abs = cents.magnitude
        let fraction = abs % 100
        return "\(sign)\(abs / 100).\(fraction < 10 ? "0" : "")\(fraction)"
    }

    private static func isDigit(_ char: Character) -> Bool { char.isASCII && char.isNumber }

    /// What was typed, with the phone's decimal separator read as a point:
    /// where it's a comma the decimal pad has no point, and "85,50" would
    /// otherwise read as $8,550.00 (commas are thousands to the server).
    static func normalized(_ typed: String, decimalSeparator: String) -> String {
        decimalSeparator == "," ? typed.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".") : typed
    }

    /// Dollars as typed ("85", "85.5", "$1,234.56", ".50") in cents, or nil
    /// for anything else (three decimals, a sign, letters); as parseCents.
    static func parse(_ input: String) -> Int? {
        let text = input.filter { !"$, ".contains($0) && !$0.isWhitespace }
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count <= 2 else { return nil }
        let whole = parts[0]
        let fraction = parts.count == 2 ? parts[1] : ""
        guard whole.allSatisfy(isDigit), fraction.allSatisfy(isDigit), fraction.count <= 2 else { return nil }
        // "12" and "12." have dollars; ".5" needs cents; "." has neither
        if whole.isEmpty && fraction.isEmpty { return nil }
        let dollars = whole.isEmpty ? 0 : Int(whole)
        guard let dollars else { return nil }
        let cents = Int(fraction.padding(toLength: 2, withPad: "0", startingAt: 0)) ?? 0
        let (scaled, overflow) = dollars.multipliedReportingOverflow(by: 100)
        // Inside JavaScript's safe integers, so the server reads the same number
        guard !overflow, scaled + cents <= 9_007_199_254_740_991 else { return nil }
        return scaled + cents
    }
}

