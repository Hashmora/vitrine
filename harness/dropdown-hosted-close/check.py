#!/usr/bin/env python3
"""Compile the actual dropdown close geometry/curves with portable CGRect shims.
Runs without UIKit or a simulator.
"""
from pathlib import Path
import os
import re
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'tweak/Sources/Redesigned/ContextMenu/SGRDropdownController.m'
source = SOURCE.read_text()


def function(name):
    start = re.search(r'^static [^\n]*\b' + name + r'\(', source, re.M).start()
    body = source.index('{', start)
    depth = 1
    end = body + 1
    while depth:
        depth += (source[end] == '{') - (source[end] == '}')
        end += 1
    return source[start:end]


names = ('morphMix', 'morphClamp', 'morphSmooth', 'morphGeometry',
         'morphRelease', 'morphLensRadius', 'dropdownLandingEase',
         'dropdownLandingLift', 'morphFlightFrame', 'dropdownLegacyAdaptation', 'dropdownLegacySpring',
         'dropdownTallLens', 'dropdownTallUnfold', 'dropdownFlightRelease', 'dropdownTallContentReveal', 'dropdownFlightClamp', 'dropdownElasticCoordinate', 'dropdownLegacyFlightFrame',
         'dropdownFlightFrame', 'dropdownLegacyCloseProgress', 'dropdownRootReverseFrame',
         'dropdownRootReverseLens', 'dropdownUsesHostedClose',
         'dropdownHostedCloseOpacity', 'dropdownHostedCloseBlur',
         'dropdownAnchorFaceOpacity', 'morphRect', 'dropdownSubmenuReturnProgress',
         'dropdownCollapseFrame', 'dropdownStackClosingTransform', 'dropdownStackClosingOpacity')
shim = r'''
#include <assert.h>
#include <math.h>
#include <stdio.h>
typedef double CGFloat;
typedef long NSInteger;
typedef int BOOL;
typedef struct {double x,y;} CGPoint;
typedef struct {double width,height;} CGSize;
typedef struct {CGPoint origin;CGSize size;} CGRect;
typedef struct {double a,b,c,d,tx,ty;} CGAffineTransform;
static CGAffineTransform CGAffineTransformMake(double a,double b,double c,double d,double tx,double ty){return (CGAffineTransform){a,b,c,d,tx,ty};}
#define MAX(a,b) ((a)>(b)?(a):(b))
#define MIN(a,b) ((a)<(b)?(a):(b))
static CGRect CGRectMake(double x,double y,double w,double h){return (CGRect){{x,y},{w,h}};}
#define CGRectGetMidX(r) ((r).origin.x+(r).size.width/2)
#define CGRectGetMidY(r) ((r).origin.y+(r).size.height/2)
#define CGRectGetMinY(r) ((r).origin.y)
#define CGRectGetMinX(r) ((r).origin.x)
#define CGRectGetMaxY(r) ((r).origin.y+(r).size.height)
#define CGRectGetMaxX(r) ((r).origin.x+(r).size.width)
static const CGFloat kRadius=30,kPlayerLaunchEnd=.42,kPlayerReleaseStart=.36;
'''
checks = r'''
static void eq(CGRect a,CGRect b) {
    assert(fabs(a.origin.x-b.origin.x)<1e-8 && fabs(a.origin.y-b.origin.y)<1e-8);
    assert(fabs(a.size.width-b.size.width)<1e-8 && fabs(a.size.height-b.size.height)<1e-8);
}
int main(void) {
    int poses=0;
    for(int bits=0;bits<32;bits++) {
        BOOL p=bits&1,s=bits&2,h=bits&4,a=bits&8,r=bits&16;
        assert(dropdownUsesHostedClose(p,s,h,a,r)==(bits==20));
    }
    assert(dropdownHostedCloseOpacity(0)==1 && dropdownHostedCloseOpacity(1)==0);
    assert(dropdownHostedCloseBlur(0)==0 && dropdownHostedCloseBlur(1)==9);
    double previous=1; long previousBlur=0;
    for(int i=0;i<=1000;i++) {
        double t=i/1000.,alpha=dropdownHostedCloseOpacity(t);
        long blur=dropdownHostedCloseBlur(t);
        assert(alpha>=0 && alpha<=previous+1e-9 && blur>=previousBlur && blur<=9);
        if(t>=.50) assert(alpha<1e-9);
        if(t<=.90) assert(dropdownAnchorFaceOpacity(1-t)==0);
        previous=alpha; previousBlur=blur;
    }
    for(int w=200;w<=360;w+=20) for(int h=180;h<=520;h+=20)
    for(int anchorY=40;anchorY<=800;anchorY+=760) for(int initial=0;initial<=2;initial++) {
        CGRect anchor=CGRectMake(330,anchorY,44,44), settled=CGRectMake(18,180,w,h);
        CGRect current=CGRectMake(18+initial*4,180-initial*6,w-initial*8,h-initial*10);
        double initialLens=initial*.22;
        eq(dropdownRootReverseFrame(anchor,settled,current,1,0,0,CGRectMake(0,0,402,874)),current);
        eq(dropdownRootReverseFrame(anchor,settled,current,1,1,0,CGRectMake(0,0,402,874)),anchor);
        assert(fabs(dropdownRootReverseLens(initialLens,1,0,anchor,0,CGRectMake(0,0,402,874))-initialLens)<1e-8);
        assert(dropdownRootReverseLens(initialLens,1,1,anchor,0,CGRectMake(0,0,402,874))==1);
        for(int i=0;i<=1000;i++) {
            double t=i/1000.;
            CGRect f=dropdownRootReverseFrame(anchor,settled,current,1,t,0,CGRectMake(0,0,402,874));
            double l=dropdownRootReverseLens(initialLens,1,t,anchor,0,CGRectMake(0,0,402,874));
            double r=morphLensRadius(f.size,l);
            assert(isfinite(f.origin.x)&&isfinite(f.origin.y)&&isfinite(f.size.width)&&isfinite(f.size.height));
            assert(f.size.width>0 && f.size.height>0 && l>=0 && l<=1);
            assert(r>=0 && 2*r<=MIN(f.size.width,f.size.height)+1e-9);
            poses++;
        }
    }
    // Actual NPV geometry: a 44pt source in the middle/lower portion of
    // a 520pt panel, plus a traditional toolbar source.
    CGRect viewport=CGRectMake(0,62,402,778);
    CGRect top=CGRectMake(337,64,44,44), topPanel=CGRectMake(131,62,250,520);
    CGRect mid=CGRectMake(337,587,44,44), midPanel=CGRectMake(131,308,250,520);
    int adaptivePoses=0;
    for(int i=0;i<=1000;i++) {
        double t=i/1000.,release=morphRelease(t);
        eq(dropdownFlightFrame(top,topPanel,t,release,1,viewport),morphFlightFrame(top,topPanel,t,release));
        CGRect shortTop=CGRectMake(131,62,250,42);
        eq(dropdownFlightFrame(top,shortTop,t,release,1,viewport),morphFlightFrame(top,shortTop,t,release));
        eq(dropdownFlightFrame(mid,midPanel,t,release,0,viewport),morphFlightFrame(mid,midPanel,t,release));
        CGRect f=dropdownFlightFrame(mid,midPanel,t,release,1,viewport);
        assert(CGRectGetMidY(f)>=CGRectGetMidY(midPanel)-11 && CGRectGetMidY(f)<=CGRectGetMidY(mid)+1e-8);
        assert(CGRectGetMinY(f)>=CGRectGetMinY(viewport)-1e-8 && CGRectGetMaxY(f)<=CGRectGetMaxY(viewport)+1e-8);
        assert(fabs(dropdownFlightRelease(top,topPanel,t,1,viewport)-release)<1e-9);
        assert(fabs(dropdownFlightRelease(mid,midPanel,t,0,viewport)-release)<1e-9);
        CGRect close=dropdownRootReverseFrame(mid,midPanel,midPanel,1,t,1,viewport);
        assert(close.size.width<=midPanel.size.width+1e-8 && close.size.width>=mid.size.width-1e-8);
        assert(close.size.height<=midPanel.size.height+1e-8 && close.size.height>=mid.size.height-1e-8);
        adaptivePoses++;
    }
    eq(dropdownFlightFrame(mid,midPanel,0,0,1,viewport),mid);
    eq(dropdownFlightFrame(mid,midPanel,1,1,1,viewport),midPanel);
    // Full NPV open (44x44 source, 250x520 final). Early visible frames
    // must resemble a rounded, compact lens, not a 167x353 vertical pill.
    for(int i=1;i<=25;i++) {
        double t=i/100.;
        CGRect f=dropdownFlightFrame(mid,midPanel,t,dropdownFlightRelease(mid,midPanel,t,1,viewport),1,viewport);
        assert(f.size.height/f.size.width<1.38);
        assert(dropdownTallContentReveal(mid,midPanel,t,1,viewport,1)<.25);
        assert(dropdownTallContentReveal(top,topPanel,t,1,viewport,.42)==.42);
        assert(dropdownTallContentReveal(mid,midPanel,t,0,viewport,.42)==.42);
    }
    CGRect early=dropdownFlightFrame(mid,midPanel,.20,dropdownFlightRelease(mid,midPanel,.20,1,viewport),1,viewport);
    assert(CGRectGetMaxX(early)>CGRectGetMaxX(mid)+6);
    CGRect half=dropdownFlightFrame(mid,midPanel,.50,dropdownFlightRelease(mid,midPanel,.50,1,viewport),1,viewport);
    assert(half.size.height>early.size.height+110);
    CGRect leftSource=CGRectMake(21,587,44,44),leftPanel=CGRectMake(21,308,250,520);
    CGRect left=dropdownFlightFrame(leftSource,leftPanel,.20,1,1,viewport);
    assert(fabs(CGRectGetMinX(left)-(402-CGRectGetMaxX(early)))<1e-8);
    assert(fabs(left.size.width-early.size.width)<1e-8 && fabs(left.size.height-early.size.height)<1e-8);
    // Centres coincide: the lens expands in place; a very short menu
    // cannot get taller than its target, and edge-clamped panels stay visible.
    for(int h=44;h<=520;h+=17)
    for(int offset=0;offset<=300;offset+=25) {
        CGRect panel=CGRectMake(130,840-h,250,h);
        CGRect anchor=CGRectMake(336,CGRectGetMidY(panel)-22+offset,44,44);
        if(CGRectGetMaxY(anchor)>840) continue;
        for(int i=0;i<=100;i++) {
            double t=i/100.;
            CGRect f=dropdownFlightFrame(anchor,panel,t,morphRelease(t),1,viewport);
            assert(isfinite(f.origin.y)&&f.size.width>0&&f.size.height>0);
            assert(CGRectGetMinY(f)>=CGRectGetMinY(viewport)-1e-8 && CGRectGetMaxY(f)<=CGRectGetMaxY(viewport)+1e-8);
            if(offset==0) {
                // The centre stays stationary unless the small elastic
                // size rebound is clamped by the safe viewport boundary.
                assert(fabs(CGRectGetMidY(f)-CGRectGetMidY(panel))<=panel.size.height*.019+1e-8);
            }
            assert(f.size.height<=fmax(anchor.size.height,panel.size.height)*1.038+1e-8);
            adaptivePoses++;
        }
        CGRect current=dropdownFlightFrame(anchor,panel,.37,morphRelease(.37),1,viewport);
        current.origin.y+=3;  // interrupted pose moved with the source
        eq(dropdownRootReverseFrame(anchor,panel,current,.37,0,1,viewport),current);
        eq(dropdownRootReverseFrame(anchor,panel,current,.37,1,1,viewport),anchor);
    }
    // Independent measurements of a native public UIButton/UIMenu on
    // iOS 26.3, source (342,568,44,44) and a six-row 250x272 panel:
    // around 62ms, 198x236; 98ms, 240x270; 185ms, 258x282;
    // settled 250x272. A busy simulator / compressed recording is not
    // a timing oracle: check an envelope of the visible motion, not
    // pixel-exact parity or Apple's private spring constants.
    CGRect nativeSource=CGRectMake(342,568,44,44), nativePanel=CGRectMake(136,340,250,272);
    double seconds[]={.062,.098,.185}, widths[]={198,240,258}, heights[]={236,270,282};
    for(int i=0;i<3;i++) {
        double t=seconds[i]/.43;
        CGRect f=dropdownFlightFrame(nativeSource,nativePanel,t,dropdownFlightRelease(nativeSource,nativePanel,t,1,viewport),1,viewport);
        assert(fabs(f.size.width-widths[i])<42 && fabs(f.size.height-heights[i])<49);
    }
    CGRect close=dropdownRootReverseFrame(nativeSource,nativePanel,nativePanel,1,.10/.27,1,viewport);
    assert(close.size.width>95 && close.size.width<175);
    eq(dropdownRootReverseFrame(nativeSource,nativePanel,nativePanel,1,0,1,viewport),nativePanel);
    eq(dropdownRootReverseFrame(nativeSource,nativePanel,nativePanel,1,1,1,viewport),nativeSource);
    assert(dropdownRootReverseLens(0,1,0,nativeSource,1,viewport)==0);
    assert(dropdownRootReverseLens(0,1,1,nativeSource,1,viewport)==1);
    printf("adaptive Legacy root: %d poses, unchanged top and System, native-video envelope and reverse endpoints\n",adaptivePoses);
    int stackPoses=0;
    CGRect target=CGRectMake(330,40,44,44);
    for(int h=100;h<=680;h+=20) for(int depth=1;depth<=7;depth++) {
        CGSize size={250,h}; CGPoint center={260,80+h/2.};
        CGFloat scale=1-.045*(depth/7.);
        CGRect start=CGRectMake(center.x-size.width*scale/2+5,center.y-size.height*scale/2-5,size.width*scale,size.height*scale);
        eq(dropdownCollapseFrame(start,target,0,0),start);
        eq(dropdownCollapseFrame(start,target,1,0),target);
        double lastW=start.size.width,lastH=start.size.height,lastAlpha=1;
        for(int i=0;i<=1000;i++) {
            double t=i/1000.;
            CGRect pose=dropdownCollapseFrame(start,target,t,0);
            CGAffineTransform tr=dropdownStackClosingTransform(pose,size,center);
            CGRect mapped=CGRectMake(center.x+tr.tx-size.width*tr.a/2,
                center.y+tr.ty-size.height*tr.d/2,size.width*tr.a,size.height*tr.d);
            eq(mapped,pose);
            double a=dropdownStackClosingOpacity(t);
            assert(isfinite(tr.a)&&isfinite(tr.d)&&isfinite(tr.tx)&&isfinite(tr.ty));
            assert(tr.a>0&&tr.d>0&&tr.b==0&&tr.c==0);
            assert(pose.size.width<=lastW+1e-8&&pose.size.height<=lastH+1e-8);
            assert(a>=0&&a<=lastAlpha+1e-8);
            lastW=pose.size.width;lastH=pose.size.height;lastAlpha=a;
            stackPoses++;
        }
        assert(lastAlpha<1e-9);
    }
    printf("OK: 32 routing combinations, 1001 blur/fade samples, %d reverse poses, %d synchronized stack poses\n",poses,stackPoses);
}
'''
with tempfile.TemporaryDirectory() as tmp:
    code = Path(tmp) / 'proof.c'
    executable = Path(tmp) / 'proof'
    code.write_text(shim+'\n'+'\n'.join(function(n) for n in names)+'\n'+checks)
    subprocess.run([os.environ.get('CC','cc'), '-std=c99','-Wall','-Wextra','-Werror',str(code),'-lm','-o',str(executable)],check=True)
    subprocess.run([str(executable)],check=True)
