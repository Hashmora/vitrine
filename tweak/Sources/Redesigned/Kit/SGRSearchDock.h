#import <UIKit/UIKit.h>

@interface SGRSearchDock : UIView
+ (instancetype)showField:(UITextField *)field close:(void (^)(void))close;
- (void)restoreField;
- (CGFloat)bottomClearanceForView:(UIView *)view;
@end

BOOL SGRSendSearchAction(UIControl *control);
