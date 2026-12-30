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
        [SGColorRGB(colors[(NSUInteger)index%7]) setFill]; UIRectFill(CGRectMake(0,0,side,side));
    }];
}
UIImage *SGRLikedSongsCover(void) { return SGRLikedSongsPicture(SGInt(SGRKeyLikedColors,0),64); }
void SGRLikedSongsCoverChanged(void) {}
void SGRLikedCoversChanged(UIImage *before,UIImage *after) {}
