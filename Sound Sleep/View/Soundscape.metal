//
//  Soundscape.metal
//  Sleep Sound
//
//  Created by Max Buchholz on 12/7/26.
//

#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

static float hash11(float p) { return fract(sin(p * 127.1) * 43758.5453); }
static float hash21(float2 p) { return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453); }

// A light layer drawn over the gradient, one look per sound. level (0...1) is the live loudness
// from the spectrum, so the picture moves with the audio.
// mode: 0 noise grain, 1 rain, 2 heavy rain, 3 swaying canopy. night (0...1) warms the light.
[[ stitchable ]] half4 soundscape(float2 pos, half4 color, float2 size, float time, float level, float mode, float night) {
    float2 uv = pos / size;
    float a = 0.0;
    if (mode < 0.5) {
        // Drifting grain over a slow haze.
        float grain = hash21(floor(pos / 2.0) + floor(time * 12.0));
        float haze = 0.5 + 0.5 * sin(uv.x * 6.0 + time * 0.3) * sin(uv.y * 4.0 - time * 0.2);
        a = grain * (0.04 + 0.12 * level) + haze * 0.06 * level;
    } else if (mode < 2.5) {
        // Rain streaks on glass: thin falling lines in some columns, faster and denser when louder.
        float columns = mode < 1.5 ? 60.0 : 110.0;
        float col = floor(uv.x * columns);
        float speed = 0.5 + hash11(col) * 0.9;
        float y = fract(uv.y * 0.8 - time * speed * (0.5 + level) + hash11(col + 7.0));
        float len = 0.05 + 0.07 * hash11(col + 3.0);
        float streak = step(y, len) * (y / len);
        float across = 1.0 - smoothstep(0.0, 0.2, abs(fract(uv.x * columns) - 0.5));
        float lit = step(mode < 1.5 ? 0.45 : 0.3, hash11(col + 11.0));
        a = streak * across * lit * (0.18 + 0.45 * level);
    } else {
        // Dappled light through a canopy that sways more as the sound swells.
        float sway = sin(time * 0.6) * (0.02 + 0.06 * level);
        float2 p = uv * float2(5.0, 8.0) + float2(sway * 10.0, 0.0);
        float leaves = sin(p.x * 3.1 + sin(p.y * 2.3 + time * 0.4)) * sin(p.y * 2.7 + sin(p.x * 1.7 - time * 0.3));
        a = smoothstep(0.55, 0.95, leaves) * (0.08 + 0.22 * level) * (1.0 - uv.y * 0.6);
    }
    a *= 1.0 - 0.5 * night;  // quieter light as the night deepens
    half3 tint = mix(half3(1.0), half3(1.0, 0.72, 0.45), half(night));
    return half4(tint * half(a), half(a));
}
