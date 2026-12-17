import SwiftUI

struct FrivikLiftMascot: View {
    let pose: MascotPose
    let size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var phase: CGFloat = 0

    init(_ pose: MascotPose, size: CGFloat) {
        self.pose = pose
        self.size = size
    }

    var body: some View {
        let activePose: MascotPose? = !reduceMotion && scenePhase == .active ? pose : nil
        Canvas { context, bounds in
            context.withCGContext { cg in
                pose.draw(in: cg, size: bounds.width, phase: activePose == nil ? 0 : phase)
            }
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: activePose) {
            phase = 0
            guard let activePose else { return }
            // Short bursts only. No display link or timer left running during a workout.
            let frames = activePose == .breathe ? 66 : activePose == .curl ? 42 : 24
            let cycles = activePose == .curl ? 1 : 2
            let start = ContinuousClock.now
            for frame in 1...(cycles * frames) {
                do {
                    try await Task.sleep(until: start + .milliseconds(40 * frame), clock: .continuous)
                } catch { return }
                phase = CGFloat(frame % frames) / CGFloat(frames)
            }
        }
    }
}
