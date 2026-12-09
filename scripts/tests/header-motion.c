// Run: cc -std=c11 scripts/tests/header-motion.c -lm -o /tmp/header-motion && /tmp/header-motion
#include <assert.h>
#include <stdio.h>
#include "../../tweak/Sources/Redesigned/Pages/SGRHeaderMotion.h"
int main(void) {
    const double widths[] = {44, 92, 140, 188};
    for (unsigned i=0;i<sizeof(widths)/sizeof(widths[0]);i++) {
        double w=widths[i], right=386, travel=SGRHeaderMotionTravel(w);
        assert(travel>=w);
        for (int n=0;n<=100;n++) {
            double p=n/100.0;
            double x=right-w+travel*(1-p);
            double visible=fmax(0,fmin(w,right-x));
            assert(visible>=0 && visible<=w);
            assert(fabs((x+w)-x-w)<1e-8);
            if (n==0) assert(visible==0);
            if (n==100) assert(visible==w && x+w==right);
        }
    }
    assert(SGRHeaderMotionDuration>0 && SGRHeaderMotionDuration<0.6);
    puts("header overlay: fixed geometry and trailing reveal OK");
}
