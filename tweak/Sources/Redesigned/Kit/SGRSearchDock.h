#import <UIKit/UIKit.h>

@interface SGRSearchDock : UIView
+ (instancetype)showField:(UITextField *)field close:(void (^)(void))close;
+ (instancetype)showField:(UITextField *)field close:(void (^)(void))close fromPreview:(UIView *)preview;
+ (instancetype)showField:(UITextField *)field close:(void (^)(void))close fromPreview:(UIView *)preview
                  handoff:(void (^)(void))handoff;
// Only playlist Find has a persistent results page with a top Back button.
- (void)enablePlaylistKeyboardParkingForPage:(UIView *)page;
@property(nonatomic, readonly, getter=isKeyboardParked) BOOL keyboardParked;
- (void)restoreField;
- (void)restoreFieldVertically;
- (CGFloat)bottomClearanceForView:(UIView *)view;
@end

BOOL SGRSendSearchAction(UIControl *control);
BOOL SGRPlaylistSearchTabBarActive(void);
void SGRPlaylistSearchTabBarDidLayout(void);
