//
//  AdjustSheet.swift
//  Sleep Sound
//
//  Created by Max Buchholz on 12/1/26.
//

import SwiftUI

// Noise color, gain and EQ, shown in a glass sheet from the Adjust button.
// ContentView owns the values and applies/saves them in its onChange handlers.
struct AdjustSheet: View {
    @Binding var noiseType: String
    @Binding var gain: Float
    @Binding var eq: [Float]
    let frequencies: [Int]
    @Namespace private var selection
    @ScaledMetric(relativeTo: .callout) private var bandLabelWidth: CGFloat = 40

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Noise color").font(.headline)
                ScrollView(.horizontal, showsIndicators: false) {
                    GlassEffectContainer(spacing: 8) {
                        HStack(spacing: 8) {
                            ForEach(SoundCatalog.noiseColors) { option in
                                noiseChip(option)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
                .sensoryFeedback(.selection, trigger: noiseType)

                HStack {
                    Text("Gain").font(.headline)
                    Slider(value: $gain, in: 0...30) { Text("Gain") }
                        .tint(.gray)
                }

                Text("Equalizer").font(.headline)
                VStack(spacing: 6) {
                    ForEach(frequencies.indices, id: \.self) { i in
                        HStack {
                            Slider(value: $eq[i], in: -42...0) { Text("\(frequencies[i]) hertz") }
                                .tint(.gray)
                            Text(bandName(frequencies[i]))
                                .font(.callout).monospacedDigit().foregroundStyle(.secondary)
                                .frame(minWidth: bandLabelWidth, alignment: .trailing)
                                .accessibilityHidden(true)  // the slider already says "125 hertz"
                        }
                    }
                }
            }
            .padding(24)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private func noiseChip(_ option: NoiseColorOption) -> some View {
        let selected = option.id == noiseType
        return Button {
            withAnimation(.bouncy) { noiseType = option.id }
        } label: {
            HStack(spacing: 6) {
                Circle().fill(option.color).frame(width: 12, height: 12)
                    .overlay(Circle().stroke(.secondary.opacity(0.4), lineWidth: 0.5))
                Text(option.name).font(.subheadline.weight(.medium))
            }
            .padding(.horizontal, 14).padding(.vertical, 9)
            .background {
                if selected {
                    Capsule().fill(.primary.opacity(0.1))
                        .stroke(.primary.opacity(0.45), lineWidth: 1.5)
                        .matchedGeometryEffect(id: "noiseSelection", in: selection)
                }
            }
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .capsule)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func bandName(_ hz: Int) -> String {
        hz >= 1000 ? "\(hz / 1000)k" : "\(hz)"
    }
}
