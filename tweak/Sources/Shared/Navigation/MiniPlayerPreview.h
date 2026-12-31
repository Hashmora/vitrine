// An illustrative settings preview. It owns no playback or navigation actions.
#import <UIKit/UIKit.h>

typedef struct {
    BOOL compact, circle, progress, next, device, like, twoLines, queueBadge;
} SGMiniPlayerPreviewState;

// Cached actual release artwork used in the miniature Home shelf and player.
UIImage *SGMiniPreviewArtwork(NSUInteger index);
void SGMiniLoadPreviewArtwork(NSUInteger index, void (^completion)(UIImage *image));

@interface SGMiniPlayerPreview : UIView
- (void)showState:(SGMiniPlayerPreviewState)state color:(UIColor *)color;
@end
