import SwiftUI

/// One person in the share editor, as picked so far
struct SharePick: Identifiable, Equatable {
    let key: String
    let name: String
    let detail: String?
    let guest: Bool
    var ticked: Bool
    var half: Bool
    /// A fixed expense's own amount, as typed
    var amount: String

    var id: String { key }
    var isPlayer: Bool { key.hasPrefix("player:") }

    init(_ member: ShareMember) {
        key = member.key
        name = member.name
        detail = member.detail
        guest = member.guest
        ticked = member.ticked
        half = member.half ?? false
        amount = member.fixedCents.map(Money.plain) ?? ""
    }

    /// A fixed amount as the server reads it; zero is allowed
    var fixedCents: Int? { Money.parse(AmountField.typed(amount)) }
}

/// Who shares an expense, as the web's ShareEditor: tick people, a full or
/// half share each (split) or each one's own amount (fixed), with Everyone,
/// No one and Match RSVPs, and each share worked out as you go.
struct ShareEditor: View {
    @Binding var rows: [SharePick]
    /// split or fixed
    let mode: String
    let totalCents: Int?
    let roundUp: Bool
    var unitCents: Int?
    var cantGo: ExpenseShares.CantGo?

    private var picked: [SharePick] { rows.filter(\.ticked) }

    /// Each picked person's share, keyed by person
    private var amounts: [String: Int] {
        if mode == "fixed" {
            return Dictionary(uniqueKeysWithValues: picked.map { ($0.key, $0.fixedCents ?? 0) })
        }
        let split = ShareMath.split(totalCents: totalCents, weights: picked.map { $0.half ? 1 : ShareMath.fullShare }, dollar: roundUp, unitCents: unitCents)
        guard split.count == picked.count else { return [:] }
        return Dictionary(uniqueKeysWithValues: zip(picked.map(\.key), split).map { ($0, $1) })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                Text("\(picked.count) of \(rows.count) picked").font(.btSmall).foregroundStyle(Palette.muted)
                Spacer(minLength: 0)
                if let cantGo, cantGo.games > 0 {
                    Button(cantGo.keys.isEmpty ? "Match RSVPs" : "Match RSVPs (−\(cantGo.keys.count))") { matchRSVPs(cantGo) }
                        .accessibilityIdentifier("matchRSVPs")
                }
                Button("Everyone") {
                    for index in rows.indices where !rows[index].guest { rows[index].ticked = true }
                }
                .accessibilityIdentifier("shareEveryone")
                Button("No one") {
                    for index in rows.indices { rows[index].ticked = false }
                }
                .foregroundStyle(Palette.muted)
                .accessibilityIdentifier("shareNoOne")
            }
            .font(.btLabel)

            Card {
                VStack(spacing: 0) {
                    ForEach($rows) { $row in
                        if row.key != rows.first?.key { Divider().padding(.leading, 52) }
                        line($row)
                    }
                }
            }
            if !picked.isEmpty, !amounts.isEmpty {
                Text("Shares add up to \(Money.format(amounts.values.reduce(0, +)))")
                    .font(.btCaption).foregroundStyle(Palette.muted).padding(.horizontal, 4)
                    .accessibilityIdentifier("sharesTotal")
            }
        }
    }

    private func line(_ row: Binding<SharePick>) -> some View {
        HStack(spacing: 10) {
            pick(row)
            if row.wrappedValue.ticked && mode == "split" { weight(row) }
            if row.wrappedValue.ticked && mode == "fixed" { fixedAmount(row) }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
    }

    private func pick(_ row: Binding<SharePick>) -> some View {
        let value = row.wrappedValue
        return Button {
                row.wrappedValue.ticked.toggle()
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: value.ticked ? "checkmark.square.fill" : "square")
                        .font(.title3)
                        .foregroundStyle(value.ticked ? Palette.primary : Palette.field)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(value.name).font(.btBody).foregroundStyle(Palette.ink).lineLimit(1)
                        let detail = [value.detail, value.guest ? "Guest" : nil, value.isPlayer ? nil : "Staff"].compactMap { $0 }
                        if !detail.isEmpty {
                            Text(detail.joined(separator: " · ")).font(.btCaption).foregroundStyle(Palette.muted)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(value.ticked ? .isSelected : [])
            .accessibilityIdentifier("share-\(value.name)")
    }

    /// Full or half, and what it comes to
    @ViewBuilder
    private func weight(_ row: Binding<SharePick>) -> some View {
        let value = row.wrappedValue
                Menu {
                    Picker("Share", selection: row.half) {
                        Text("Full share").tag(false)
                        Text("Half share").tag(true)
                    }
                } label: {
                    HStack(spacing: 2) {
                        Text(value.half ? "Half" : "Full")
                        Image(systemName: "chevron.up.chevron.down").font(.caption2)
                    }
                    .font(.btLabel)
                    .frame(minHeight: 44)
                }
                .accessibilityLabel("\(value.name)'s share")
                .accessibilityIdentifier("weight-\(value.name)")
                Text(amounts[value.key].map(Money.format) ?? "–")
                    .font(.btBodyStrong)
                    .foregroundStyle(Palette.ink)
                    .frame(minWidth: 72, alignment: .trailing)
    }

    private func fixedAmount(_ row: Binding<SharePick>) -> some View {
        let value = row.wrappedValue
        return HStack(spacing: 2) {
                    Text("$").foregroundStyle(Palette.muted)
                    TextField("0.00", text: row.amount)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .accessibilityLabel("\(value.name)'s amount")
                        .accessibilityIdentifier("amount-\(value.name)")
                }
                .font(.btBody)
                .frame(width: 96)
                .padding(.horizontal, 8)
                .frame(minHeight: 40)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(value.fixedCents == nil ? Palette.danger : Palette.field, lineWidth: 1))
    }

    /// Unticks regular players who can't make any of the games and ticks the rest; guests and staff stay
    private func matchRSVPs(_ cantGo: ExpenseShares.CantGo) {
        for index in rows.indices where rows[index].isPlayer && !rows[index].guest {
            rows[index].ticked = !cantGo.keys.contains(rows[index].key)
        }
    }

    /// Why it can't be saved yet, or nil
    static func problem(_ rows: [SharePick], mode: String) -> String? {
        let picked = rows.filter(\.ticked)
        if picked.isEmpty { return "Pick who shares it." }
        if mode == "fixed" && picked.contains(where: { $0.fixedCents == nil }) { return "Enter each person's amount in dollars, like 49 or 49.50." }
        return nil
    }

    /// The form fields the server reads (readShares): who, and each one's weight or amount
    static func fields(_ rows: [SharePick], mode: String) -> [String: ExpenseBody.Value] {
        let picked = rows.filter(\.ticked)
        var fields: [String: ExpenseBody.Value] = ["share": .list(picked.map(\.key))]
        for row in picked {
            if mode == "fixed" {
                fields["amount:\(row.key)"] = .text(AmountField.typed(row.amount))
            } else {
                fields["weight:\(row.key)"] = .number(row.half ? 1 : ShareMath.fullShare)
            }
        }
        return fields
    }
}
