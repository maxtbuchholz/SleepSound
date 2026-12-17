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
    @State private var dragMinutes: Int?
    private let maxMinutes = 300
    static let presets = [1, 5, 10, 15, 30, 45, 60, 90, 120, 180, 240, 300]

    private var minutes: Int { dragMinutes ?? viewModel.timerMinutes }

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
            dismiss()
        } label: {
            Text(title).font(.subheadline)
                .foregroundStyle(selected ? theme.glow : theme.muted)
                .frame(maxWidth: .infinity, minHeight: 44)
                .overlay(Capsule().stroke(selected ? theme.accent : theme.muted.opacity(0.4), lineWidth: 1))
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var dial: some View {
        GeometryReader { geo in
            let size = geo.size.width
            let radius = size / 2 - 16
            let fraction = Double(minutes) / Double(maxMinutes)
            let angle = Angle.degrees(fraction * 360 - 90)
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
                    .offset(x: cos(angle.radians) * radius, y: sin(angle.radians) * radius)
                VStack(spacing: 2) {
                    Text(minutes == 0 ? "Off" : Self.short(minutes))
                        .font(.system(size: 44, weight: .light, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Text("drag to set").font(.caption).foregroundStyle(theme.muted)
                }
            }
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: minutes)
            .contentShape(.circle)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let dx = value.location.x - size / 2, dy = value.location.y - size / 2
                        var degrees = atan2(dy, dx) * 180 / .pi + 90
                        if degrees < 0 { degrees += 360 }
                        var m = Int((degrees / 360 * Double(maxMinutes) / 5).rounded()) * 5
                        // Don't jump across the top: stop at Off or at 5 hours instead.
                        if minutes > 250 && m < 50 { m = maxMinutes }
                        if minutes < 50 && m > 250 { m = 0 }
                        dragMinutes = min(m, maxMinutes)
                    }
                    .onEnded { _ in
                        if let dragMinutes { viewModel.setSleepTimer(minutes: dragMinutes) }
                        dragMinutes = nil
                    }
            )
            .sensoryFeedback(.selection, trigger: minutes)   // a tick at every 5-minute detent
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
