import SwiftUI

/// This version is below the server's minSupported (GET /config said
/// update_required, or any call answered 426). Nothing else works until the
/// update, so there's no way past it.
struct UpdateRequiredView: View {
    let info: AppModel.UpdateInfo

    var body: some View {
        CenteredMessage(
            systemImage: "arrow.down.app",
            title: "Update BenchTalk",
            message: "This version is too old to keep your team in step. The update takes a minute, and you stay signed in."
        ) {
            if let store = info.storeURL {
                Link("Open the App Store", destination: store).buttonStyle(.btPrimary)
            } else {
                Text("The update isn't in the App Store yet. Install the newest build from TestFlight.")
                    .font(.btSmall)
                    .foregroundStyle(Palette.muted)
                    .multilineTextAlignment(.center)
            }
            Text(versions)
                .font(.btSmall)
                .foregroundStyle(Palette.muted)
                .multilineTextAlignment(.center)
        }
    }

    private var versions: String {
        if let minimum = info.minimum {
            "You have \(info.current). The oldest that is still supported is \(minimum)."
        } else {
            "You have \(info.current)."
        }
    }
}

/// The first /config got no answer. Signing in, or anything else, waits for
/// the server; nobody is signed out for being offline.
struct UnreachableView: View {
    @Environment(AppModel.self) private var model
    @State private var trying = false

    var body: some View {
        CenteredMessage(
            systemImage: "wifi.exclamationmark",
            title: "Can't reach BenchTalk",
            message: "Check your connection, then try again."
        ) {
            Button {
                Task {
                    trying = true
                    await model.refresh()
                    trying = false
                }
            } label: {
                BusyLabel(title: "Try again", busy: trying)
            }
            .buttonStyle(.btPrimary)
            .disabled(trying)
        }
    }
}

/// An icon, a title, a sentence, and actions at the bottom.
struct CenteredMessage<Actions: View>: View {
    let systemImage: String
    let title: String
    let message: String
    @ViewBuilder var actions: Actions

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            Image(systemName: systemImage)
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(Palette.primary)
                .frame(width: 76, height: 76)
                .background(Palette.primarySoft, in: .rect(cornerRadius: 20))
                .accessibilityHidden(true)
            Text(title)
                .font(.btDisplay)
                .foregroundStyle(Palette.ink)
                .multilineTextAlignment(.center)
                .padding(.top, 24)
                .accessibilityAddTraits(.isHeader)
            Text(message)
                .font(.btBody)
                .foregroundStyle(Palette.muted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 320)
                .padding(.top, 12)
            Spacer()
            VStack(spacing: 16) { actions }
        }
        .padding(24)
        .background(EntryGround())
    }
}

#Preview("Update") {
    UpdateRequiredView(info: .init(current: "0.1.0", minimum: "1.0.0", storeURL: nil))
}
