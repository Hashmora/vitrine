#pragma once
#include <math.h>

// Visual fit to the recorded full cycle, not Apple private animator constants.
// A stationary broad backdrop is revealed by a rounded mask. Geometry and
// opacity are compositor animations; no display link or repeated layout.
static const double SGRHeaderMotionDuration = 0.36;
static const double SGRHeaderOutgoingDuration = 0.13;
static inline double SGRHeaderMotionPeak(double from, double to, double available) {
    return fmin(available, fmax(from, to) + fmin(16.0, fmax(from, to)*0.12));
}
static inline double SGRHeaderMotionStart(double from, double to) {
    return to > from ? fmax(1.0, fmin(from, to*0.28)) : fmax(1.0, from);
}
