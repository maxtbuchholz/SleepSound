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
    @Environment(\.theme) private var theme
    @ScaledMetric(relativeTo: .title2) private var bubble: CGFloat = 62
    @State private var dragging: [String: Float] = [:]   // live level while a finger is on a bubble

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
                ForEach(Array(SoundCatalog.sounds.enumerated()), id: \.element.id) { i, sound in
                    let angle = angles[i] * .pi / 180
                    let dir = CGVector(dx: cos(angle), dy: sin(angle) * stretch)
                    let dirLength = (dir.dx * dir.dx + dir.dy * dir.dy).squareRoot()
                    let level = dragging[sound.id] ?? viewModel.levels[sound.id] ?? 0
                    let distance = far - CGFloat(level) * (far - near)
                    bubbleView(sound, level: level)
                        .opacity(hidden ? 0 : 1)
                        .position(x: mid.x + dir.dx * distance, y: mid.y + dir.dy * distance)
                        .gesture(
                            DragGesture(minimumDistance: 4)
                                .onChanged { value in
                                    // Only the movement along the bubble's own spoke counts.
                                    let start = far - CGFloat(viewModel.levels[sound.id] ?? 0) * (far - near)
                                    let along = (value.translation.width * dir.dx + value.translation.height * dir.dy) / (dirLength * dirLength)
                                    let new = Float((far - (start + along)) / (far - near))
                                    dragging[sound.id] = min(max(new, 0), 1)
                                    viewModel.setLevel(dragging[sound.id]!, for: sound.id, publish: false)
                                }
                                .onEnded { _ in
                                    viewModel.setLevel(dragging[sound.id] ?? 0, for: sound.id)
                                    dragging[sound.id] = nil
                                }
                        )
                        .animation(.spring(response: 0.35, dampingFraction: 0.7), value: dragging[sound.id] == nil ? level : nil)
                }
            }
        }
        .sensoryFeedback(.selection, trigger: viewModel.audioFile)
    }

    private func bubbleView(_ sound: SoundOption, level: Float) -> some View {
        let on = level > 0
        return VStack(spacing: 4) {
            ZStack {
                Circle().trim(from: 0, to: CGFloat(level))
                    .stroke(theme.accent, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: sound.symbol)
                    .font(.title2.weight(.light))
            }
            .frame(width: bubble, height: bubble)
            .background(Circle().stroke(theme.muted.opacity(0.25), lineWidth: 1))
            Text(sound.name).font(.subheadline.weight(.medium))
        }
        .foregroundStyle(on ? theme.glow : theme.muted)
        .contentShape(.rect)
        .onTapGesture { solo(sound) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(sound.name)
        .accessibilityValue(on ? "\(Int((level * 100).rounded())) percent" : "Off")
        .accessibilityHint("Tap to play only this sound. Swipe up or down to change its volume in the mix.")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { solo(sound) }
        .accessibilityAdjustableAction { direction in
            let step: Float = direction == .increment ? 0.1 : -0.1
            viewModel.setLevel((viewModel.levels[sound.id] ?? 0) + step, for: sound.id)
        }
    }

    private func solo(_ sound: SoundOption) {
        withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) {
            viewModel.changeAudioFile(audioFile: sound.id, currentlyPlaying: viewModel.isPlaying)
        }
        Haptics.play(sound: sound.id)
    }
}
