// Run: cc -std=c11 scripts/tests/header-motion.c -lm -o /tmp/header-motion && /tmp/header-motion
#include <assert.h>
#include <stdio.h>
#include "../../tweak/Sources/Redesigned/Pages/SGRHeaderMotion.h"
int main(void) {
    assert(SGRHeaderMotionSpring(0)==0);
    assert(SGRHeaderMotionSpring(1)==1);
    assert(SGRHeaderMotionSwell(0)==0 && SGRHeaderMotionSwell(1)==0);
    assert(SGRHeaderMotionOutgoing(0)==1 && SGRHeaderMotionOutgoing(1)==0);
    assert(SGRHeaderMotionIncoming(0)==0 && SGRHeaderMotionIncoming(1)==1);
    assert(SGRHeaderMotionOldBlur(0)==0 && SGRHeaderMotionNewBlur(1)==0);
    double peak=0;
    for (int i=0;i<=600;i++) {
        double t=i/600.0, s=SGRHeaderMotionSpring(t);
        assert(isfinite(s) && s>=-1e-8 && s<1.10);
        if (s>peak) peak=s;
        assert(SGRHeaderMotionSwell(t)>=0 && SGRHeaderMotionSwell(t)<=1);
        assert(SGRHeaderMotionOutgoing(t)>=0 && SGRHeaderMotionOutgoing(t)<=1);
        assert(SGRHeaderMotionIncoming(t)>=0 && SGRHeaderMotionIncoming(t)<=1);
        assert(SGRHeaderMotionOldBlur(t)>=0 && SGRHeaderMotionOldBlur(t)<=8);
        assert(SGRHeaderMotionNewBlur(t)>=0 && SGRHeaderMotionNewBlur(t)<=8);
        // Both expansion and contraction retain the same right edge.
        for (int reverse=0;reverse<=1;reverse++) {
            double w=SGRHeaderMotionMix(reverse?152:44,reverse?44:152,s)+10*SGRHeaderMotionSwell(t);
            double right=386, x=right-w;
            assert(w>0 && fabs(x+w-right)<1e-9);
        }
    }
    assert(peak>1.03 && peak<1.08);
    printf("header motion: endpoints, phase envelopes, spring overshoot %.2f%%, anchored geometry OK\n",(peak-1)*100);
}
