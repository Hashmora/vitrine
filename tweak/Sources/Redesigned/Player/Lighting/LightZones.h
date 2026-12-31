#import <UIKit/UIKit.h>
#define SGRKeyLightZones @"spotifyglass.redesign.player.lightZones"
typedef NS_ENUM(NSInteger, SGRLightZone){SGRLightEdge,SGRLightRim,SGRLightArtwork,SGRLightControls,SGRLightZoneCount};
typedef NS_ENUM(NSInteger, SGRLightMode){SGRLightNone,SGRLightUniform,SGRLightFromArtwork};
typedef struct { SGRLightMode mode; NSInteger rgb,intensity,spread,speed; BOOL pulse; } SGRLightSpec;
extern NSNotificationName const SGRLightZonesChanged;
NSArray<NSString *> *SGRLightZoneNames(void);
BOOL SGRLightEnabled(void);
SGRLightSpec SGRLightRead(SGRLightZone zone);
void SGRLightWrite(SGRLightZone zone,SGRLightSpec spec);
void SGRLightResetZone(SGRLightZone zone);
void SGRLightResetAll(void);
void SGRLightNotify(void);
NSString *SGRLightSummary(void);
UIViewController *SGRLightSettingsPage(void);

// Pure ornamental layer: no account, media lookup, player control or audio input.
// All explicit frames are in local view coordinates. The artwork and controls
// above this view remain untouched.
@interface SGRLightDecoration : UIView
@property(nonatomic) CGRect artworkRect,controlsRect;
@property(nonatomic,strong) UIColor *artworkColor;
@property(nonatomic) BOOL motionAllowed;
- (void)reload;
@end
