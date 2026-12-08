import SwiftUI

/// Shown until /config and /me answer. Its first frame matches the system
/// launch screen (Info.plist UILaunchScreen: `launch` ground, LaunchTile
/// centred), so the hand-over doesn't jump: then the colours start to drift,
/// the centre circle and halfway line draw in, and the wordmark rises.
struct LaunchView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawn = false
    @State private var risen = false

    var body: some View {
        ZStack {
            Palette.launch
            if reduceMotion {
                mesh(time: 0)
            } else {
                TimelineView(.animation) { context in
                    mesh(time: context.date.timeIntervalSinceReferenceDate)
                }
            }
            pitch
            Image("LaunchTile")
                .shadow(color: .black.opacity(0.35), radius: 18, y: 14)
                .scaleEffect(risen ? 1 : 0.94)
            Text("BenchTalk")
                .font(.btWordmark(34))
                .foregroundStyle(Palette.onPrimary)
                .offset(y: 94)
                .offset(y: risen ? 0 : 10)
                .opacity(risen ? 1 : 0)
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("BenchTalk, loading")
        .onAppear {
            if reduceMotion {
                drawn = true
                risen = true
                return
            }
            withAnimation(.timingCurve(0.65, 0, 0.35, 1, duration: 1.1)) { drawn = true }
            withAnimation(.spring(response: 0.55, dampingFraction: 0.55).delay(0.2)) { risen = true }
        }
    }

    /// The centre circle and halfway line of a pitch.
    private var pitch: some View {
        ZStack {
            Rectangle()
                .fill(Palette.onPrimary.opacity(0.14))
                .frame(height: 2)
                .scaleEffect(x: drawn ? 1 : 0)
            Circle()
                .trim(from: 0, to: drawn ? 1 : 0)
                .stroke(Palette.onPrimary.opacity(0.18), lineWidth: 2)
                .frame(width: 220, height: 220)
                .rotationEffect(.degrees(-90))
            RadialGradient(colors: [Palette.onPrimary.opacity(drawn ? 0.28 : 0), .clear], center: .center, startRadius: 0, endRadius: 110)
                .frame(width: 220, height: 220)
        }
    }

    /// Primary, plum, teal and a little coral, drifting slowly.
    private func mesh(time: TimeInterval) -> some View {
        let drift = { (speed: Double, phase: Double) -> Float in Float(sin(time * speed + phase) * 0.18) }
        return MeshGradient(
            width: 3, height: 3,
            points: [
                [0, 0], [0.5, 0], [1, 0],
                [0, 0.5 + drift(0.31, 1)], [0.5 + drift(0.23, 0), 0.5 + drift(0.27, 2)], [1, 0.5 + drift(0.19, 3)],
                [0, 1], [0.5 + drift(0.29, 4), 1], [1, 1],
            ],
            colors: [
                Palette.primary, Palette.launch, Palette.game,
                Palette.launch, Palette.launch, Palette.game,
                Palette.practice, Palette.launch, Palette.coral.opacity(0.55),
            ]
        )
        .opacity(0.9)
    }
}

#Preview { LaunchView() }
