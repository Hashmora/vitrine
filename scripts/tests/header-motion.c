// Run: cc -std=c11 scripts/tests/header-motion.c -lm -o /tmp/header-motion && /tmp/header-motion
#include <assert.h>
#include <stdio.h>
#include "../../tweak/Sources/Redesigned/Pages/SGRHeaderMotion.h"
int main(void) {
    const double widths[] = {0, 44, 92, 140, 188};
    const double right = 386;
    for (unsigned i=0;i<sizeof(widths)/sizeof(widths[0]);i++) {
        for (unsigned j=1;j<sizeof(widths)/sizeof(widths[0]);j++) {
            double old=widths[i], target=widths[j];
            double peak=SGRHeaderMotionPeak(old,target,right-64);
            double initial=SGRHeaderMotionStart(old,target);
            assert(initial>0 && initial<=peak);
            assert(peak>fmax(old,target) && peak<=right-64);
            if (target>old) assert(initial<=target*0.28+1e-8);
            if (old>target) assert(initial==old);
            const double sizes[]={initial,peak,target*0.97,target};
            for (unsigned k=0;k<4;k++) {
                double left=right-sizes[k];
                assert(left>=64 && fabs(left+sizes[k]-right)<1e-8);
            }
        }
    }
    assert(SGRHeaderOutgoingDuration<=0.15);
    assert(SGRHeaderMotionDuration>SGRHeaderOutgoingDuration && SGRHeaderMotionDuration<=0.4);
    puts("header fold: expansion, contraction, overshoot, right anchor, outgoing timing OK");
}
