#import <UIKit/UIKit.h>
typedef NS_ENUM(NSInteger,SGRQueueQuickControl){SGRQueueQuickShuffle,SGRQueueQuickRepeat,SGRQueueQuickAutoMix,SGRQueueQuickInfinity,SGRQueueQuickNight,SGRQueueQuickCount};
typedef struct {
    BOOL enabled[SGRQueueQuickCount],active[SGRQueueQuickCount];
    NSInteger repeat; // 0 off, 1 context, 2 track, -1 unknown
    BOOL autoMixKnown; // a configured setting, never evidence of a current transition
} SGRQueueQuickState;
typedef struct {
    BOOL trusted,shuffleAllowed,repeatAllowed,shuffleOn,repeatContext,repeatTrack;
    BOOL mixKnown,mixConfigured,autoplayKnown,autoplayOn;
    BOOL currentTrack,validDuration,nativeTimer,ownTimer,ownEndOfTrack;
} SGRQueueQuickInput;
SGRQueueQuickState SGRQueueQuickStateFor(SGRQueueQuickInput input);
// The owner passes only confirmed legitimate availability and rechecks at the point of action.
@interface SGRQueueQuickControls : UIView
@property(nonatomic)SGRQueueQuickState state;
@property(nonatomic,strong)UIColor *accent;
@property(nonatomic)CGFloat margin;
@property(nonatomic,copy)void(^chosen)(SGRQueueQuickControl control);
- (void)setTrackTitle:(NSString*)title artist:(NSString*)artist image:(UIImage*)image;
- (void)setTrackImage:(UIImage*)image;
- (CGFloat)heightForRoom:(CGFloat)room;
- (BOOL)chooseControl:(SGRQueueQuickControl)control;
@end
// Existing reported duration in milliseconds, nil if unavailable or invalid.
NSString *SGRQueueTimeLabel(id value);
NSTimeInterval SGRQueueRowEntryDelay(NSUInteger index);
void SGRQueueAnimateEntry(UICollectionViewCell *cell,NSUInteger index,BOOL reduceMotion);
void SGRQueueResetEntry(UICollectionViewCell *cell);
