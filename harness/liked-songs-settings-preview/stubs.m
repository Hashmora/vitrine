#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Redesigned/Library/Library.h"
#import "Redesigned/Playlist/Playlist.h"
NSString *const SGMotionChangedNotification = @"harness-motion-change";
NSArray<SGModSection *> *SGKnownFlags(NSArray<SGModSection *> *sections) { return sections; }
BOOL SGRLibraryPinnedRowAvailable(void) { return YES; }
// The host cover cache is not present in the standalone settings harness.
// Render independent synthetic swatches; no account or media lookups.
UIImage *SGRLikedSongsPicture(NSInteger index, CGFloat side) {
    static const NSInteger colors[]={0x5347A8,0xCE7250,0x247F9B,0x47855B,0xB44B8D,0x55555A,0x1ED760};
    return [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(side,side)] imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGContextRef c=ctx.CGContext;
        UIColor*color=SGColorRGB(colors[(NSUInteger)index%7]);
        CGColorSpaceRef space=CGColorSpaceCreateDeviceRGB();
        CGGradientRef gradient=CGGradientCreateWithColors(space,(__bridge CFArrayRef)@[(id)color.CGColor,(id)[UIColor colorWithWhite:.17 alpha:1].CGColor],NULL);
        CGContextDrawLinearGradient(c,gradient,CGPointZero,CGPointMake(side,side),0);CGGradientRelease(gradient);CGColorSpaceRelease(space);
        UIImage*heart=[[UIImage systemImageNamed:@"heart.fill"] imageWithTintColor:UIColor.whiteColor renderingMode:UIImageRenderingModeAlwaysOriginal];
        [heart drawInRect:CGRectMake(side*.30,side*.33,side*.40,side*.34)];
    }];
}
UIImage *SGRLikedSongsCover(void) { return SGRLikedSongsPicture(SGInt(SGRKeyLikedColors,0),64); }
void SGRLikedSongsCoverChanged(void) {}
void SGRLikedCoversChanged(UIImage *before,UIImage *after) {}
