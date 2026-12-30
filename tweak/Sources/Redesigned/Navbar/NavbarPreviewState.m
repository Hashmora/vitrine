#import "Core/SGCore.h"
#import "Navbar.h"
#import "NavbarPreviewState.h"
#import "Redesigned/NowPlayingBar/NowPlayingBar.h"

SGMiniPlayerPreviewState SGRMiniPlayerPreviewState(BOOL minimized, UIWindow *window) {
    BOOL slim = SGRBarSlim(window);
    BOOL compact = SGRIsBarCompact(window) || (minimized && SGHidden(SGRKeyNavbarCompact));
    id likeFlag = SGFlagOverride(SGRBarLikeFlag);
    return (SGMiniPlayerPreviewState){
        .compact = compact,
        .circle = SGInt(SGRKeyBarArtworkShape, slim ? SGRBarArtworkShapeRoundedSquare : SGRBarArtworkShapeCircle) == SGRBarArtworkShapeCircle,
        .progress = SGRIsBarProgressEnabled(),
        // The minimized inline row carries play and optionally the device button, not Next/Like.
        .next = !minimized && SGFlag(SGRKeyBarNextButton, slim),
        .device = !SGHidden(SGRHideBarConnect) && (!minimized || SGHidden(SGRKeyBarInlineConnect)),
        .like = !minimized && !SGFlag(SGRHideBarLike, slim || (likeFlag && ![likeFlag boolValue])),
        .twoLines = !minimized,
    };
}
