import Foundation
import Observation
import UIKit
import UserNotifications

/// Push notifications on this phone (account.push): whether they're allowed,
/// this install's token, and where a tapped notification leads. AppModel
/// sends the token to the server (PUT /push/device) whenever iOS hands one
/// over, which it does on every launch once notifications are allowed.
///
/// Which notifications come is account-wide (Settings' switches); this is
/// only whether this phone gets them.
@Observable
final class PushCenter {
    /// The one the app delegate reports to.
    static let shared = PushCenter()

    enum Permission: Equatable {
        /// Never asked: the app's own ask comes first (`asking`), then iOS's.
        case notAsked
        case allowed
        /// Turned off in iOS Settings; only the Settings app can turn it back on.
        case denied
    }

    private(set) var permission: Permission = .notAsked
    /// This install's APNs token, hex, once iOS has given it.
    private(set) var token: String?
    /// The notification just tapped, for FamilyHome (or the web) to open.
    var pending: PushRoute?
    /// Goes up when a notification arrives with the app open, so badges reload.
    private(set) var arrivals = 0
    /// True while the app's own "Know when practice moves" ask shows.
    var asking = false

    /// Called with each token iOS gives (AppModel sends it to the server).
    var onToken: ((String) -> Void)?

    /// Reads whether notifications are allowed, and registers for a token if so.
    func refresh() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral: permission = .allowed
        case .denied: permission = .denied
        default: permission = .notAsked
        }
        if permission == .allowed { UIApplication.shared.registerForRemoteNotifications() }
    }

    /// iOS's own prompt. Only after the person tapped Allow on the app's ask.
    func requestPermission() async {
        let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        await refresh()
        if !granted, permission == .notAsked { permission = .denied }
    }

    // MARK: From the app delegate

    func registered(_ deviceToken: Data) {
        let hex = deviceToken.map { String(format: "%02x", $0) }.joined()
        token = hex
        onToken?(hex)
    }

    func arrived() { arrivals += 1 }

    /// Signed out: this phone stops getting that account's notifications even
    /// if the server never heard about the sign-out (offline). Signing in again
    /// registers afresh.
    func forget() {
        token = nil
        pending = nil
        UIApplication.shared.unregisterForRemoteNotifications()
    }

    func tapped(url: String?) { pending = PushRoute(url: url) }

    // MARK: Asking once

    private static let askedKey = "pushAsked"

    /// After the first RSVP or message: shows the app's ask once, if iOS hasn't been asked yet.
    func askIfNew(defaults: UserDefaults = .standard) {
        guard permission == .notAsked, !defaults.bool(forKey: Self.askedKey) else { return }
        defaults.set(true, forKey: Self.askedKey)
        asking = true
    }

    /// Which APNs host this build's tokens work on. Builds Xcode installs
    /// carry a development profile ("sandbox"); TestFlight and App Store
    /// builds have no embedded profile and use production.
    static let environment: String = {
        #if targetEnvironment(simulator)
        return "sandbox"
        #else
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url) else { return "production" }
        return apsEnvironment(inProfile: data) == "development" ? "sandbox" : "production"
        #endif
    }()

    /// The aps-environment entitlement in a provisioning profile, whose plist
    /// sits as plain text inside the signed file.
    nonisolated static func apsEnvironment(inProfile data: Data) -> String? {
        guard let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex) else { return nil }
        let plist = data[start.lowerBound..<end.upperBound]
        guard let dict = try? PropertyListSerialization.propertyList(from: plist, format: nil) as? [String: Any],
              let entitlements = dict["Entitlements"] as? [String: Any] else { return nil }
        return entitlements["aps-environment"] as? String
    }
}

/// Hands iOS's push callbacks to the app's PushCenter.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        PushCenter.shared.registered(deviceToken)
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: any Error) {
        // No token (no network, or a simulator that can't): the next launch tries again
    }

    /// With the app open: show it as a banner anyway, and reload badges.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        await MainActor.run { PushCenter.shared.arrived() }
        return [.banner, .list, .sound]
    }

    /// Tapped: open what it's about.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let url = response.notification.request.content.userInfo["url"] as? String
        await MainActor.run { PushCenter.shared.tapped(url: url) }
    }
}
