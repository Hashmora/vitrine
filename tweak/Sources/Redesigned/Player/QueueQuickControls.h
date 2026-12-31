#import <UIKit/UIKit.h>
typedef NS_ENUM(NSInteger,SGRQueueQuickControl){SGRQueueQuickShuffle,SGRQueueQuickRepeat,SGRQueueQuickAutoMix,SGRQueueQuickInfinity,SGRQueueQuickNight,SGRQueueQuickCount};
typedef struct {
    BOOL enabled[SGRQueueQuickCount],active[SGRQueueQuickCount];
    NSInteger repeat; // 0 off, 1 context, 2 track, -1 unknown
    BOOL autoMixKnown,autoplayKnown,transportKnown; // readouts, never authorization or evidence of a transition
} SGRQueueQuickState;
typedef struct {
    BOOL trusted,transportReported,shuffleAllowed,repeatAllowed,shuffleOn,repeatContext,repeatTrack;
    BOOL mixKnown,mixConfigured,autoplayKnown,autoplayOn,autoplayActionAllowed;
    BOOL currentTrack,validDuration,nativeTimer,ownTimer,ownEndOfTrack;
} SGRQueueQuickInput;
SGRQueueQuickState SGRQueueQuickStateFor(SGRQueueQuickInput input);
// Independent account-setting availability, never a transport authorization.
BOOL SGRQueueAutoplayAllowed(BOOL nativeSetter, BOOL music, BOOL known);
BOOL SGRQueueAutoplaySectionVisible(BOOL known, BOOL hasNativeRows);
NSString *SGRQueueForecastTitle(SGRQueueQuickState quick, BOOL futureSleep, BOOL currentSleep, BOOL autoplaySaveFailed, BOOL recommendationsReported, NSString *clock);
// Saturated accent from the current real cover, nil when neutral or unreliable.
UIColor *SGRQueueArtworkAccent(UIImage *image);
// A strictly validated, view-scoped future occurrence plan. No player commands.
typedef NS_ENUM(NSInteger,SGRQueueSleepDecision){SGRQueueSleepWaiting,SGRQueueSleepReady,SGRQueueSleepCancelled};
@interface SGRQueueSleepPlan : NSObject
@property(nonatomic,readonly,copy) NSString *target;
@property(nonatomic,readonly) SGRQueueSleepDecision decision;
- (instancetype)initWithSequence:(NSArray<NSString*> *)sequence context:(NSString *)context target:(NSString *)target position:(NSTimeInterval)position duration:(NSTimeInterval)duration tick:(NSTimeInterval)tick;
- (SGRQueueSleepDecision)observeSequence:(NSArray<NSString*> *)sequence context:(NSString *)context position:(NSTimeInterval)position duration:(NSTimeInterval)duration tick:(NSTimeInterval)tick eligible:(BOOL)eligible;
@end

// The owner passes only confirmed legitimate availability and rechecks at the point of action.
@interface SGRQueueQuickControls : UIView
@property(nonatomic)SGRQueueQuickState state;
@property(nonatomic,strong)UIColor *accent;
@property(nonatomic)CGFloat margin;
@property(nonatomic)BOOL hidesTrackHeading; // the inline player already renders it
// Current-track timer or conservative verified view-scoped future plan.
@property(nonatomic,copy)NSString *sleepCaption;
@property(nonatomic)BOOL futureSleep;
@property(nonatomic)BOOL sleepCanDrag;
- (UIView *)sleepDragHandle;
- (UIColor *)sleepBoundaryColor;
@property(nonatomic,copy)void(^chosen)(SGRQueueQuickControl control);
- (void)setTrackTitle:(NSString*)title artist:(NSString*)artist image:(UIImage*)image;
- (void)setTrackImage:(UIImage*)image;
- (CGFloat)heightForRoom:(CGFloat)room;
- (BOOL)chooseControl:(SGRQueueQuickControl)control;
@end
// Existing reported duration in milliseconds, nil if unavailable or invalid.
NSString *SGRQueueTimeLabel(id value);
// All duration values are the reported milliseconds, never inferred from names.
NSTimeInterval SGRQueueDurationSeconds(id value);
NSTimeInterval SGRQueueRemainingSeconds(NSArray *durations);
NSArray *SGRQueueProjectedEnds(NSArray *durations,NSTimeInterval currentLeft,NSDate *now,BOOL project);
NSTimeInterval SGRQueueRowEntryDelay(NSUInteger index);
void SGRQueuePrepareEntry(UICollectionViewCell *cell);
void SGRQueueAnimateEntry(UICollectionViewCell *cell,NSUInteger index,BOOL reduceMotion);
void SGRQueueResetEntry(UICollectionViewCell *cell);

// The real queue content includes a measured, noninteractive leading spacer.
CGFloat SGRQueueHeadingOffset(CGFloat contentOffset, CGFloat headingStart, CGFloat headingHeight);
CGFloat SGRQueueHeadingOpacity(CGFloat offset, CGFloat headingHeight);
// The action row moves with the cover until it reaches the top, then stays.
CGFloat SGRQueuePinnedControlsOrigin(CGFloat contentOffset, CGFloat headingStart, CGFloat trackHeadingHeight);
NSCollectionLayoutSection *SGRQueueHeadingSpacer(CGFloat height);
void SGRQueuePinContinueHeader(NSCollectionLayoutSection *section);
