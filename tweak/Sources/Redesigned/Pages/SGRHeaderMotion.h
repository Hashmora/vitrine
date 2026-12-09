#pragma once
#include <math.h>

// Compositor-only page overlay: the incoming pane keeps its final dimensions.
// A stationary trailing clip prevents it from drawing past the right anchor.
// Timing is a visual approximation, not an extracted Apple runtime constant.
static const double SGRHeaderMotionDuration = 0.42;
static inline double SGRHeaderMotionTravel(double width) {
    return fmax(1.0, width);
}
