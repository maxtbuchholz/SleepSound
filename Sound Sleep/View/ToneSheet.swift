//
//  ToneSheet.swift
//  Sleep Sound
//
//  Created by Max Buchholz on 12/1/26.
//

import SwiftUI

// Volume, the tone pad and the noise color up front; the EQ is tucked under Fine-tune.
// Changes go straight to the view model, which applies and saves them.
struct ToneSheet: View {
    @Bindable var viewModel: AudioContentViewModel
    @Environment(\.theme) private var theme
    @State private var showEQ = false
    @State private var detent = Self.compact
    private static let compact = PresentationDetent.fraction(0.64)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text("Tone").font(.headline.weight(.medium)).frame(maxWidth: .infinity)

                section("Volume") {
                    LampSlider(name: "Volume", value: $viewModel.volume, range: 0...1)
                }

                TonePad(warmth: $viewModel.tone.warmth, distance: $viewModel.tone.distance)
                    .frame(height: 160)

                section("Noise color") {
                    // The knob fades while a color that isn't on the line is chosen.
                    LampSlider(name: "Noise color", value: Binding { Float(viewModel.tone.spectrum) } set: { viewModel.tone.setSpectrum(Double($0)) },
                               range: 0...1, track: [Color(hex: 0x7A4A2A), Color(hex: 0xC8776E), Color(hex: 0xE6DCD0)],
                               spokenValue: viewModel.tone.noiseType.capitalized)
                        .opacity(viewModel.tone.onSpectrum ? 1 : 0.4)
                    HStack {
                        Text("brown"); Spacer(); Text("pink"); Spacer(); Text("white")
                    }
                    .font(.footnote).foregroundStyle(theme.muted)
                    .accessibilityHidden(true)
                }

                DisclosureGroup(isExpanded: $showEQ) {
                    fineTune.padding(.top, 14)
                } label: {
                    Text("Fine-tune EQ").font(.subheadline.weight(.medium)).foregroundStyle(theme.text)
                        .frame(minHeight: 44)
                }
            }
            .padding(24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([Self.compact, .large], selection: $detent)
        .onChange(of: showEQ) { detent = showEQ ? .large : Self.compact }
        .sensoryFeedback(trigger: viewModel.tone.noiseType) { _, new in new == "brown" ? nil : .selection }  // brown thumps instead
        .onChange(of: viewModel.tone.noiseType) {
            if viewModel.tone.noiseType == "brown" { Haptics.thump() }
        }
    }

    private var fineTune: some View {
        VStack(alignment: .leading, spacing: 22) {
            EQCurve(eq: $viewModel.tone.eq, frequencies: viewModel.frequencies)
            section("Boost") {
                LampSlider(name: "Boost", value: $viewModel.tone.gain, range: 0...30)
            }
            section("Other noise colors") {
                HStack(spacing: 8) {
                    ForEach(SoundCatalog.noiseColors.filter { ["green", "blue", "violet"].contains($0.id) }) { chip($0) }
                }
            }
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.subheadline.weight(.medium)).accessibilityHidden(true)  // the control says it too
            content()
        }
    }

    private func chip(_ option: NoiseColorOption) -> some View {
        let selected = option.id == viewModel.tone.noiseType
        return Button {
            withAnimation(.easeInOut(duration: 0.4)) { viewModel.tone.choose(option.id) }
        } label: {
            Text(option.name).font(.subheadline)
                .foregroundStyle(selected ? theme.glow : theme.muted)
                .frame(maxWidth: .infinity, minHeight: 44)
                .overlay(Capsule().stroke(selected ? theme.accent : theme.muted.opacity(0.4), lineWidth: 1))
                .contentShape(.capsule)
        }
        .buttonStyle(PressStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// Across: warm to bright. Down: close to distant.
private struct TonePad: View {
    @Binding var warmth: Double
    @Binding var distance: Double
    @Environment(\.theme) private var theme
    @State private var grab: (at: CGPoint, warmth: Double, distance: Double)?
    private let inset: CGFloat = 38  // keeps the knob off the labels

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width - inset * 2, h = geo.size.height - inset * 2
            let knob = CGPoint(x: inset + w * (warmth + 1) / 2, y: inset + h * distance)
            ZStack {
                RoundedRectangle(cornerRadius: 18)
                    .fill(LinearGradient(colors: [theme.accent.opacity(0.28), theme.text.opacity(0.1)], startPoint: .leading, endPoint: .trailing))
                    .stroke(theme.muted.opacity(0.3), lineWidth: 1)
                VStack {
                    Text("close"); Spacer(); Text("distant")
                }
                .padding(.vertical, 8)
                HStack {
                    Text("warm"); Spacer(); Text("bright")
                }
                .padding(.horizontal, 12)
                Circle().fill(theme.glow)
                    .frame(width: 22, height: 22)
                    .shadow(color: theme.accent, radius: 12)
                    .position(knob)
            }
            .font(.footnote).foregroundStyle(theme.muted)
            .contentShape(.rect)
            // Moves from where the knob was, so a stray touch changes nothing.
            .gesture(DragGesture(minimumDistance: 4, coordinateSpace: .global).onChanged { drag in
                let from = grab?.at == drag.startLocation ? grab! : (at: drag.startLocation, warmth: warmth, distance: distance)
                grab = from
                warmth = min(max(from.warmth + drag.translation.width / w * 2, -1), 1)
                distance = min(max(from.distance + drag.translation.height / h, 0), 1)
            }.onEnded { _ in grab = nil })
        }
        .accessibilityRepresentation {
            VStack {
                Slider(value: $warmth, in: -1...1) { Text("Warm to bright") }
                Slider(value: $distance, in: 0...1) { Text("Close to distant") }
            }
        }
    }
}

// A dim slider: the system one has a bright white thumb. With `track` colors it's a spectrum instead of a fill.
private struct LampSlider: View {
    let name: String
    @Binding var value: Float
    let range: ClosedRange<Float>
    var track: [Color]?
    var spokenValue: String?
    @Environment(\.theme) private var theme
    @State private var grab: (at: CGPoint, value: Float)?
    private let knob: CGFloat = 24

    var body: some View {
        GeometryReader { geo in
            let travel = geo.size.width - knob
            let x = travel * CGFloat((value - range.lowerBound) / (range.upperBound - range.lowerBound))
            ZStack(alignment: .leading) {
                if let track {
                    Capsule().fill(LinearGradient(colors: track, startPoint: .leading, endPoint: .trailing)).frame(height: 8)
                } else {
                    Capsule().fill(theme.muted.opacity(0.25)).frame(height: 4)
                    Capsule().fill(theme.accent).frame(width: x + knob / 2, height: 4)
                }
                Circle().fill(theme.glow).frame(width: knob, height: knob).offset(x: x)
            }
            .frame(maxHeight: .infinity)
            .contentShape(.rect)
            // Moves from where the knob was, so a stray touch can't turn the volume all the way up.
            .gesture(DragGesture(minimumDistance: 4, coordinateSpace: .global).onChanged { drag in
                let from = grab?.at == drag.startLocation ? grab! : (at: drag.startLocation, value: value)
                grab = from
                let moved = Float(drag.translation.width / travel) * (range.upperBound - range.lowerBound)
                value = min(max(from.value + moved, range.lowerBound), range.upperBound)
            }.onEnded { _ in grab = nil })
        }
        .frame(height: 44)
        .accessibilityRepresentation {
            if let spokenValue {
                Slider(value: $value, in: range) { Text(name) }.accessibilityValue(spokenValue)
            } else {
                Slider(value: $value, in: range) { Text(name) }
            }
        }
    }
}

// The EQ as one curve: drag anywhere to pull the band under your finger up or down.
private struct EQCurve: View {
    @Binding var eq: [Float]
    let frequencies: [Int]
    @Environment(\.theme) private var theme
    @State private var grab: (at: CGPoint, band: Int, value: Float)?
    private let height: CGFloat = 170

    var body: some View {
        VStack(spacing: 6) {
            GeometryReader { geo in
                let column = geo.size.width / CGFloat(eq.count)
                let points = eq.enumerated().map { i, value in
                    CGPoint(x: column * (CGFloat(i) + 0.5), y: 10 + (height - 20) * CGFloat(value / Tone.eqRange.lowerBound))
                }
                ZStack {
                    ForEach(points.indices, id: \.self) { i in
                        Capsule().fill(theme.muted.opacity(0.2))
                            .frame(width: 2, height: height - 20)
                            .position(x: points[i].x, y: height / 2)
                    }
                    Path { path in
                        path.move(to: points[0])
                        for (a, b) in zip(points, points.dropFirst()) {
                            let mid = (a.x + b.x) / 2
                            path.addCurve(to: b, control1: CGPoint(x: mid, y: a.y), control2: CGPoint(x: mid, y: b.y))
                        }
                    }
                    .stroke(theme.accent, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    ForEach(points.indices, id: \.self) { i in
                        Circle().fill(theme.glow).frame(width: 16, height: 16).position(points[i])
                    }
                }
                .contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 4, coordinateSpace: .global).onChanged { drag in
                    let band = min(max(Int((drag.startLocation.x - geo.frame(in: .global).minX) / column), 0), eq.count - 1)
                    let from = grab?.at == drag.startLocation ? grab! : (at: drag.startLocation, band: band, value: eq[band])
                    grab = from
                    let moved = Float(drag.translation.height / (height - 20)) * Tone.eqRange.lowerBound
                    eq[from.band] = min(max(from.value + moved, Tone.eqRange.lowerBound), Tone.eqRange.upperBound)
                }.onEnded { _ in grab = nil })
            }
            .frame(height: height)
            HStack(spacing: 0) {
                ForEach(frequencies, id: \.self) { hz in
                    Text(hz >= 1000 ? "\(hz / 1000)k" : "\(hz)").frame(maxWidth: .infinity)
                }
            }
            .font(.caption).monospacedDigit().foregroundStyle(theme.muted)
        }
        .accessibilityRepresentation {
            HStack {
                ForEach(frequencies.indices, id: \.self) { i in
                    Slider(value: $eq[i], in: Tone.eqRange) { Text("\(frequencies[i]) hertz") }
                }
            }
        }
    }
}
