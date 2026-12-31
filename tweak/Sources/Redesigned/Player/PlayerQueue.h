// The queue in the player, in place of the cover: what played above, then the songs the listener queued, the rest of the
// album or playlist and autoplay's. PlayerLyrics.x shows it where the lyrics go, and makes it only as it opens.
#import <UIKit/UIKit.h>

@interface SGRQueueView : UIView
// From the view's sides to the covers and the handles.
@property (nonatomic) CGFloat margin;
// Measured cover/title area above the controls, in the same scrolling content.
@property (nonatomic) CGFloat trackHeadingHeight;
@property (nonatomic, copy) void (^headingScrolled)(CGFloat offset);
@property (nonatomic, readonly) CGFloat headingOffset;
// Play one ordered entrance when the parent stage actually begins to appear.
- (void)beginEntranceAfterDelay:(NSTimeInterval)delay;
@property (nonatomic, readonly) BOOL selecting;
@property (nonatomic, readonly) UIView *selectionActions;
// Host places these actual actions over the normal transport geometry.
@property (nonatomic, copy) BOOL (^selectionChanged)(BOOL active, UIView *actions);
- (void)endSelection;

@end

// Whether the queue button opens this list now. Spotify's own page opens with the switch off, with Spotify's DJ or Vitrine
// DJ, whose queue has its own page and order, in a Jam, where others choose too, and where this Spotify lacks what the list needs.
BOOL SGRPlayerQueueFits(void);
// Capture the original eligibility guard at launch, from the existing gated initializer.
void SGRQueueNoteLaunch(void);
// Why the songs to come are not the listener's alone, a DJ's or a Jam's, for the log; nil when they are.
NSString *SGRPlayerQueueTaken(void);
