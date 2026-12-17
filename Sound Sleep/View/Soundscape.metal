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

// A faint warm light drawn over the room, one look per sound.
// mode: 0 noise grain, 1 rain, 2 heavy rain, 3 swaying canopy.
[[ stitchable ]] half4 soundscape(float2 pos, half4 color, float2 size, float time, float mode) {
    float2 uv = pos / size;
    float a = 0.0;
    if (mode < 0.5) {
        // Still grain, so nothing flickers, under a slowly drifting haze.
        float grain = hash21(floor(pos / 2.0));
        float haze = 0.5 + 0.5 * sin(uv.x * 6.0 + time * 0.3) * sin(uv.y * 4.0 - time * 0.2);
        a = grain * 0.1 + haze * 0.03;
    } else if (mode < 2.5) {
        // Rain streaks on glass: thin falling lines in some columns.
        float columns = mode < 1.5 ? 60.0 : 110.0;
        float col = floor(uv.x * columns);
        float speed = 0.5 + hash11(col) * 0.9;
        float y = fract(uv.y * 0.8 - time * speed * 0.5 + hash11(col + 7.0));
        float len = 0.05 + 0.07 * hash11(col + 3.0);
        float streak = step(y, len) * (y / len);
        float across = 1.0 - smoothstep(0.0, 0.2, abs(fract(uv.x * columns) - 0.5));
        float lit = step(mode < 1.5 ? 0.45 : 0.3, hash11(col + 11.0));
        a = streak * across * lit * 0.4;
    } else {
        // Dappled light through a canopy.
        float sway = sin(time * 0.6) * 0.05;
        float2 p = uv * float2(5.0, 8.0) + float2(sway * 10.0, 0.0);
        float leaves = sin(p.x * 3.1 + sin(p.y * 2.3 + time * 0.4)) * sin(p.y * 2.7 + sin(p.x * 1.7 - time * 0.3));
        a = smoothstep(0.55, 0.95, leaves) * 0.2 * (1.0 - uv.y * 0.6);
    }
    return half4(half3(1.0, 0.72, 0.45) * half(a), half(a));
}
