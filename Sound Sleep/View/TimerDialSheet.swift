//
//  TimerDialSheet.swift
//  Sleep Sound
//
//  Created by Max Buchholz on 12/7/26.
//

import SwiftUI

// Sleep timer: turn the dial (5-minute detents with a tick, up to 5 hours) or pick a preset.
struct TimerDialSheet: View {
    let viewModel: AudioContentViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var numeralSize: CGFloat = 44  // SheetStyle caps the text size
    @State private var dragged: Double?   // how far round the finger is, 0...1
    @GestureState private var touching = false
    private let maxMinutes = 300
    static let presets = [1, 5, 10, 15, 30, 45, 60, 90, 120, 180, 240, 300]

    private var minutes: Int { dragged.map { Int(($0 * Double(maxMinutes) / 5).rounded()) * 5 } ?? viewModel.timerMinutes }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                Text("Sleep timer").font(.headline.weight(.medium))
                dial.frame(width: 250, height: 250)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], spacing: 8) {
                    preset("Off", minutes: 0)
                    ForEach(Self.presets, id: \.self) { preset(Self.name($0), minutes: $0) }
                }
            }
            .padding(24)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private func preset(_ title: String, minutes: Int) -> some View {
        let selected = viewModel.timerMinutes == minutes
        return Button {
            viewModel.setSleepTimer(minutes: minutes)
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            dismiss()
        } label: {
            Text(title).font(.subheadline)
                .foregroundStyle(selected ? theme.glow : theme.muted)
                .frame(maxWidth: .infinity, minHeight: 44)
                .overlay(Capsule().stroke(selected ? theme.accent : theme.muted.opacity(0.4), lineWidth: 1))
                .contentShape(.capsule)
        }
        .buttonStyle(PressStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var dial: some View {
        GeometryReader { geo in
            let size = geo.size.width
            let radius = size / 2 - 16
            let fraction = dragged ?? Double(minutes) / Double(maxMinutes)
            ZStack {
                ForEach(0..<60) { i in
                    Capsule().fill(theme.muted.opacity(i % 6 == 0 ? 0.7 : 0.3))
                        .frame(width: 2, height: i % 6 == 0 ? 10 : 5)
                        .offset(y: -radius + 18)
                        .rotationEffect(.degrees(Double(i) * 6))
                }
                Circle().stroke(theme.accent.opacity(0.15), lineWidth: 4).padding(16)
                Circle().trim(from: 0, to: fraction)
                    .stroke(theme.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(16)
                Circle().fill(theme.glow).frame(width: 26, height: 26)
                    .shadow(color: theme.accent, radius: 10)
                    .offset(y: -radius)
                    .rotationEffect(.degrees(fraction * 360))  // travels along the arc, not across it
                VStack(spacing: 2) {
                    Text(minutes == 0 ? "Off" : Self.short(minutes))
                        .font(.system(size: numeralSize, weight: .light, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: 165)  // inside the tick marks
                        .contentTransition(.numericText())
                    Text("drag to set").font(.caption).foregroundStyle(theme.muted)
                }
            }
            .animation(dragged != nil || reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 1), value: fraction)
            .contentShape(.circle)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($touching) { _, touching, _ in touching = true }
                    .onChanged { value in
                        let dx = value.location.x - size / 2, dy = value.location.y - size / 2
                        var turn = atan2(dy, dx) / (2 * .pi) + 0.25
                        if turn < 0 { turn += 1 }
                        // Don't jump across the top: stop at Off or at 5 hours instead.
                        if minutes > 250 && turn < 1 / 6 { turn = 1 }
                        if minutes < 50 && turn > 5 / 6 { turn = 0 }
                        dragged = turn
                    }
            )
            // Also runs when the system takes the touch away, which onEnded doesn't.
            .onChange(of: touching) {
                guard !touching, dragged != nil else { return }
                viewModel.setSleepTimer(minutes: minutes)
                dragged = nil
            }
            // A tick at every 5-minute detent; presets have their own tap.
            .sensoryFeedback(trigger: minutes) { _, _ in dragged != nil ? .selection : nil }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Sleep timer dial")
        .accessibilityValue(minutes == 0 ? "Off" : Self.name(minutes))
        .accessibilityAdjustableAction { direction in
            let step = direction == .increment ? 5 : -5
            viewModel.setSleepTimer(minutes: min(max(viewModel.timerMinutes + step, 0), maxMinutes))
        }
    }

    static func name(_ minutes: Int) -> String {
        switch minutes {
        case 1: "1 minute"
        case 60: "1 hour"
        case let m where m > 60 && m % 60 == 0: "\(m / 60) hours"
        default: "\(minutes) minutes"
        }
    }

    static func short(_ minutes: Int) -> String {
        minutes < 60 ? "\(minutes)m" : (minutes % 60 == 0 ? "\(minutes / 60)h" : "\(minutes / 60)h \(minutes % 60)m")
    }
}
