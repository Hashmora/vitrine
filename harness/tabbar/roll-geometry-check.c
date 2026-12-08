// Portable check of the actual compact-circle roll geometry.
#include <assert.h>
#include <stdio.h>
#include "TabBarGeometry.h"
int main(void) {
    assert(fabs(SGRTabPinnedSearchWidth(402, 62, 8, 290)-290)<1e-8);
    assert(fabs(SGRTabPinnedThreeSlotWidth(290)-100.6666666667)<1e-8);
    assert(fabs(SGRTabPinnedThreeSlotCenter(290,0)-54.3333333333)<1e-8);
    assert(fabs(SGRTabPinnedThreeSlotCenter(290,2)-235.6666666667)<1e-8);
    assert(fabs(SGRTabSearchFieldWidth(402, 28, 48, 12)-286)<1e-8);
    unsigned rows = 0;
    for (int host = 320; host <= 500; ++host) {
        for (int track = 40; track <= 80; ++track) {
            double rowTop = 798, hostY = 720, mid = track / 2.0;
            double shift = SGRTabSearchPlayerShift(rowTop, 8, track, hostY, mid);
            double bottom = hostY + mid + shift + track/2.0;
            assert(fabs(rowTop-bottom-8)<1e-8);
            assert(fabs(SGRTabCenteredOrigin(mid, 48)+24-mid)<1e-8);
            assert(fabs(28+48+12+SGRTabSearchFieldWidth(host, 28, 48, 12)+28-host)<1e-8);
            ++rows;
        }
    }
    printf("compact/search geometry: %u configurations passed\n", rows);
    unsigned chords = 0;
    for (int h = 40; h <= 80; ++h) for (int w = 100; w <= 500; ++w) {
        double r = fmin(24.0, h/2.0), inset = fmax(8, SGRTabProgressInset(r, 1));
        assert(w - 2*inset > 0);
        assert(hypot(r-inset, r-1) <= r+1e-8);
        ++chords;
    }
    printf("progress capsule chords: %u configurations passed\n", chords);
    unsigned n = 0;
    for (int host = 320; host <= 500; ++host) {
        for (int count = 2; count <= 8; ++count) {
            for (int split = 0; split <= 1; ++split) {
                double h = 62, apart = split ? 70 : 0;
                double w = SGRTabPlatterWidth(host, apart, count);
                double x = floor((host-w-apart)/2), cx = 21+24, r = 24;
                double shift = SGRTabRollShift(x,h,cx);
                double local = cx-x-shift;
                assert(fabs(x+shift+local-cx)<1e-8);
                assert(local >= h/2-1e-8 && local <= w-h/2+1e-8);
                assert(local-r>=0 && local+r<=w);
                // The smaller circle is wholly within the rounded full capsule.
                for (int a=0; a<360; ++a) {
                    double t=a*3.141592653589793/180, px=local+r*cos(t), py=h/2+r*sin(t);
                    double nearest=fmax(h/2,fmin(w-h/2,px));
                    assert(hypot(px-nearest,py-h/2)<=h/2+1e-8);
                    ++n;
                }
            }
        }
    }
    printf("roll geometry: %u boundary points passed\n", n);
    return 0;
}
