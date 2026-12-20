//
//  SoundMixer.swift
//  Sleep Sound
//
//  Created by Max Buchholz on 12/7/26.
//

import SwiftUI

// The sounds float around the orb, lit when they play. Pulling a bubble toward the center makes it
// louder, pushing it out to the edge silences it. Tapping a bubble plays that sound on its own.
struct SoundMixer<Center: View>: View {
    let viewModel: AudioContentViewModel
    let orbDiameter: CGFloat
    var hidden = false   // the sleep screen keeps only the center
    @ViewBuilder let center: () -> Center
    @ScaledMetric(relativeTo: .title2) private var bubble: CGFloat = 62

    // Diagonal spots around the orb: Noise top left, Rain top right, Rain 2 bottom left, Trees bottom right.
    private let angles: [Double] = [-135, -45, 135, 45]

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let mid = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let near = orbDiameter / 2 + bubble / 2 + 26  // room for the name under the bubble
            let far = max(near + 30, side / 2 - bubble / 2 - 14)
            // Spokes stretch vertically on tall screens so the bubbles use the whole height.
            let stretch = min(1.7, max(1, geo.size.height / max(geo.size.width, 1)))
            ZStack {
                center().position(mid)
                ForEach(Array(Sound.allCases.enumerated()), id: \.element) { i, sound in
                    let angle = angles[i] * .pi / 180
                    SoundBubble(viewModel: viewModel, sound: sound, size: bubble,
                                spoke: Spoke(mid: mid, dir: CGVector(dx: cos(angle), dy: sin(angle) * stretch), near: near, far: far))
                        .opacity(hidden ? 0 : 1)
                }
            }
        }
    }
}

// The line a bubble slides along: level 0 at the far end, 1 at the near end.
struct Spoke {
    let mid: CGPoint
    let dir: CGVector
    let near: CGFloat
    let far: CGFloat

    // Only the movement along the spoke counts. Goes past 0...1 when the finger does.
    func level(from start: Float, dragged: CGSize) -> CGFloat {
        let along = (dragged.width * dir.dx + dragged.height * dir.dy) / (dir.dx * dir.dx + dir.dy * dir.dy)
        return CGFloat(start) - along / (far - near)
    }

    // Past either end the bubble follows less and less, up to 40 points.
    func position(at level: CGFloat) -> CGPoint {
        let inside = min(max(level, 0), 1)
        let past = abs(level - inside) * (far - near)
        let give = 40 * (1 - 1 / (past * 0.55 / 40 + 1))
        let distance = far - inside * (far - near) + (level > 1 ? -give : give)
        return CGPoint(x: mid.x + dir.dx * distance, y: mid.y + dir.dy * distance)
    }

    // A flick carries on (outward mutes, inward goes full); a slow release stays where it was let go.
    func landing(from start: Float, dragged: CGSize, predicted: CGSize) -> Float {
        let released = level(from: start, dragged: dragged), thrown = level(from: start, dragged: predicted)
        let flicked = abs(thrown - released) * (far - near) > 60
        return Float(min(max(flicked ? thrown : released, 0), 1))
    }
}

private struct SoundBubble: View {
    let viewModel: AudioContentViewModel
    let sound: Sound
    let size: CGFloat
    let spoke: Spoke
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    // The level when the finger landed, where the finger is now (unclamped), and when it last moved.
    @State private var drag: (start: Float, level: CGFloat, moved: Date)?
    @GestureState private var touching = false

    private var saved: Float { viewModel.levels[sound] ?? 0 }
    private var settle: Animation { .spring(response: 0.35, dampingFraction: 0.85) }

    var body: some View {
        let level = drag?.level ?? CGFloat(saved)
        bubble
            .position(spoke.position(at: level))
            // One gesture for both: with a separate tap, drags shorter than about 20 points counted as taps.
            .gesture(
                DragGesture(minimumDistance: 4)
                    .updating($touching) { _, touching, _ in touching = true }
                    .onChanged { value in
                        let start = drag?.start ?? saved
                        let level = spoke.level(from: start, dragged: value.translation)
                        drag = (start, level, .now)
                        viewModel.setLevel(Float(level), for: sound, publish: false)
                    }
                    .onEnded { value in
                        guard let (start, _, moved) = drag else { return }
                        drag = nil
                        // SwiftUI keeps the old speed after the finger stops, so a rest before letting go isn't a flick.
                        let rested = Date.now.timeIntervalSince(moved) > 0.1
                        viewModel.setLevel(spoke.landing(from: start, dragged: value.translation, predicted: rested ? value.translation : value.predictedEndTranslation), for: sound)
                    }
                    .exclusively(before: TapGesture().onEnded { solo() })
            )
            .onChange(of: touching) {
                // The system took the touch away (a call, a sheet), so onEnded never came.
                guard !touching, let level = drag?.level else { return }
                drag = nil
                viewModel.setLevel(Float(level), for: sound)
            }
            .animation(drag != nil || reduceMotion ? nil : settle, value: level)
    }

    private var bubble: some View {
        let on = saved > 0
        return VStack(spacing: 4) {
            ZStack {
                Circle().trim(from: 0, to: CGFloat(saved))
                    .stroke(theme.accent, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: sound.symbol)
                    .font(.title2.weight(.light))
            }
            .frame(width: size, height: size)
            .background(Circle().stroke(theme.muted.opacity(0.25), lineWidth: 1))
            Text(sound.name).font(.subheadline.weight(.medium))
        }
        .foregroundStyle(on ? theme.glow : theme.muted)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(sound.name)
        .accessibilityValue(on ? "\(Int((saved * 100).rounded())) percent" : "Off")
        .accessibilityHint("Tap to play only this sound. Swipe up or down to change its volume in the mix.")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { solo() }
        .accessibilityAdjustableAction { direction in
            viewModel.setLevel(saved + (direction == .increment ? 0.1 : -0.1), for: sound)
        }
    }

    private func solo() {
        withAnimation(reduceMotion ? .easeInOut(duration: 0.3) : settle) { viewModel.solo(sound) }
        Haptics.play(sound)
    }
}
