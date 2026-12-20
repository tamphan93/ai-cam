// Core Image warp kernels (biên dịch với -fcikernel, xem project.yml).
#include <metal_stdlib>
using namespace metal;
#include <CoreImage/CoreImage.h>

extern "C" {
namespace coreimage {

// "Local translation warp" (Gustafsson 1993): đẩy vùng quanh `center` về phía `target`
// trong bán kính `radius`. Dùng để gọn má / thon hàm.
float2 translateWarp(float2 center, float2 target, float radius, destination dest) {
    float2 p = dest.coord();
    float2 offset = target - center;
    float2 d = p - center;
    float dist2 = dot(d, d);
    float r2 = radius * radius;
    if (dist2 >= r2) { return p; }
    float o2 = dot(offset, offset);
    float ratio = (r2 - dist2) / (r2 - dist2 + o2);
    ratio = ratio * ratio;
    return p - ratio * offset;
}

// Phóng to cục bộ quanh `center` (mắt to). strength 0...~0.4.
float2 scaleWarp(float2 center, float radius, float strength, destination dest) {
    float2 p = dest.coord();
    float2 d = p - center;
    float dist = length(d);
    if (dist >= radius) { return p; }
    float t = dist / radius;
    float k = 1.0 - strength * (1.0 - t * t);
    return center + d * k;
}

}
}
