#!/usr/bin/env python3
"""Portable checks of the actual Chrome corner and shared selection poses.
Does not substitute for UIKit gesture or animation testing.
"""
from pathlib import Path
import os
import re
import subprocess
import tempfile

root = Path(__file__).resolve().parents[2]
source = (root / 'tweak/Sources/Redesigned/ContextMenu/SGRDropdownController.m').read_text()


def function(name):
    start = re.search(r'^static [^\n]*\b' + name + r'\(', source, re.M).start()
    end = source.index('{', start) + 1
    depth = 1
    while depth:
        depth += (source[end] == '{') - (source[end] == '}')
        end += 1
    return source[start:end]


shim = r'''
#include <assert.h>
#include <math.h>
#include <stdio.h>
typedef double CGFloat;
typedef struct {double x,y;} CGPoint;
typedef struct {double width,height;} CGSize;
typedef struct {double a,b,c,d,tx,ty;} CGAffineTransform;
#define MAX(a,b) ((a)>(b)?(a):(b))
#define MIN(a,b) ((a)<(b)?(a):(b))
static const CGAffineTransform CGAffineTransformIdentity={1,0,0,1,0,0};
static int reduce;
static int UIAccessibilityIsReduceMotionEnabled(void){return reduce;}
static CGAffineTransform CGAffineTransformMake(double a,double b,double c,double d,double tx,double ty){return (CGAffineTransform){a,b,c,d,tx,ty};}
'''
checks = r'''
int main(void) {
    unsigned corners=0,poses=0;
    for(int w=200;w<=420;w+=10) for(int h=44;h<=800;h+=7)
        for(int x=-1;x<=1;x+=2) for(int y=-1;y<=1;y+=2) {
            CGSize size={w,h}; CGPoint corner={x,y};
            reduce=0;
            CGAffineTransform t=chromeMenuTransform(size,corner);
            assert(t.a>0 && t.a<0.5 && t.a==t.d && t.b==0 && t.c==0);
            // UIKit's transform is about the centre: the selected corner stays fixed.
            assert(fabs(t.a*w*x/2+t.tx-w*x/2.0)<1e-8);
            assert(fabs(t.d*h*y/2+t.ty-h*y/2.0)<1e-8);
            reduce=1;
            t=chromeMenuTransform(size,corner);
            assert(t.a==1 && t.d==1 && t.tx==0 && t.ty==0);
            corners++;
        }
    for(int x=-1000;x<=1000;x+=20) for(int y=-1000;y<=1000;y+=20) {
        CGAffineTransform t=dropdownSelectionPose((CGPoint){x,y},(CGSize){250,520},(CGPoint){1,1});
        assert(t.a>=0.98 && t.a<=1.02 && t.d>=0.98 && t.d<=1.02);
        assert(fabs(t.tx)<=5 && fabs(t.ty)<=5);
        assert(t.b==0 && t.c==0);
        poses++;
    }
    printf("OK: %u fixed-corner / Reduce Motion combinations, %u bounded selection poses\n",corners,poses);
}
'''
with tempfile.TemporaryDirectory() as tmp:
    code = Path(tmp)/'proof.c'
    executable = Path(tmp)/'proof'
    code.write_text(shim+'\n'+function('chromeMenuTransform')+'\n'+function('dropdownSelectionPose')+'\n'+checks)
    subprocess.run([os.environ.get('CC','cc'),'-std=c99','-Wall','-Wextra','-Werror',str(code),'-lm','-o',str(executable)],check=True)
    subprocess.run([str(executable)],check=True)
