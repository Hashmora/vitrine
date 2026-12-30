// An illustrative settings preview. It owns no playback or navigation actions.
#import <UIKit/UIKit.h>

typedef struct {
    BOOL compact, circle, progress, next, device, like, twoLines, queueBadge;
} SGMiniPlayerPreviewState;

@interface SGMiniPlayerPreview : UIView
- (void)showState:(SGMiniPlayerPreviewState)state color:(UIColor *)color;
@end
