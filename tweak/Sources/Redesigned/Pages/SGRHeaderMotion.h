#pragma once
#include <math.h>

// Visual fit to the supplied iOS 26.3 recording, not Apple runtime constants.
// A slightly underdamped width spring and a separate, transient inflation.
static const double SGRHeaderMotionDuration = 0.60;
static inline double SGRHeaderMotionClamp(double t) { return fmax(0,fmin(1,t)); }
static inline double SGRHeaderMotionMix(double a,double b,double t) { return a+(b-a)*t; }
static inline double SGRHeaderMotionEase(double t) {
    t=SGRHeaderMotionClamp(t); return t*t*(3-2*t);
}
static inline double SGRHeaderMotionSpring(double t) {
    t=SGRHeaderMotionClamp(t);
    if (t>=1) return 1;
    const double damping=0.68, frequency=17.5;
    // Give the outgoing artwork a short optical lead-in before changing width.
    const double wd=frequency*sqrt(1-damping*damping);
    const double sec=fmax(0,t-0.16)*SGRHeaderMotionDuration;
    return 1-exp(-damping*frequency*sec)*(cos(wd*sec)+damping*frequency/wd*sin(wd*sec));
}
static inline double SGRHeaderMotionSwell(double t) {
    return SGRHeaderMotionEase(t/0.28)*(1-SGRHeaderMotionEase((t-0.28)/0.42));
}
static inline double SGRHeaderMotionOutgoing(double t) { return 1-SGRHeaderMotionEase(t/0.36); }
static inline double SGRHeaderMotionIncoming(double t) { return SGRHeaderMotionEase((t-0.24)/0.54); }
static inline double SGRHeaderMotionOldBlur(double t) { return 8*SGRHeaderMotionEase(t/0.28); }
static inline double SGRHeaderMotionNewBlur(double t) { return 8*(1-SGRHeaderMotionEase((t-0.28)/0.50)); }
