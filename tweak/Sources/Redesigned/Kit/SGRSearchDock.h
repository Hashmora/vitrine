#import <UIKit/UIKit.h>

@interface SGRSearchDock : UIView
+ (instancetype)showField:(UITextField *)field close:(void (^)(void))close;
+ (instancetype)showField:(UITextField *)field close:(void (^)(void))close fromPreview:(UIView *)preview;
+ (instancetype)showField:(UITextField *)field close:(void (^)(void))close fromPreview:(UIView *)preview
                  handoff:(void (^)(void))handoff;
- (void)restoreField;
- (void)restoreFieldVertically;
- (CGFloat)bottomClearanceForView:(UIView *)view;
@end

BOOL SGRSendSearchAction(UIControl *control);
