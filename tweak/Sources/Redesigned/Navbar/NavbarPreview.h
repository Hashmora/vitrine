#import "Shared/Navigation/MiniPlayerPreview.h"

// Settings-only container for the existing expanded tab-bar preview and illustrative mini player.
@interface SGRNavbarPreview : UIView
- (instancetype)initWithTabBar:(UIView *)tabBar;
@property (nonatomic, readonly) BOOL minimized;
@property (nonatomic, copy) void (^modeChanged)(void);
- (void)setMinimizeAvailable:(BOOL)available;
- (void)selectMinimized;
- (void)selectExpanded;
- (void)showState:(SGMiniPlayerPreviewState)state leading:(UIImage *)leading trailing:(UIImage *)trailing
           color:(UIColor *)color tabColor:(UIColor *)tabColor ink:(UIColor *)ink compactTabs:(BOOL)compactTabs;
@end
