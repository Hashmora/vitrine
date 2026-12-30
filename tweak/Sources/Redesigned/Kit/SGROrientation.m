#import "SGROrientation.h"
#import <objc/runtime.h>
#import "Core/SGCore.h"

@implementation SGRDropdownRootController {
    UIInterfaceOrientationMask _orientationMask;
}

- (instancetype)initWithSourceWindow:(UIWindow *)window {
    if (!(self = [super initWithNibName:nil bundle:nil])) return nil;
    // The device can already be sideways while the presenting scene remains portrait.
    UIInterfaceOrientation orientation = window.windowScene.interfaceOrientation;
    switch (orientation) {
        case UIInterfaceOrientationPortrait: _orientationMask = UIInterfaceOrientationMaskPortrait; break;
        case UIInterfaceOrientationPortraitUpsideDown: _orientationMask = UIInterfaceOrientationMaskPortraitUpsideDown; break;
        case UIInterfaceOrientationLandscapeLeft: _orientationMask = UIInterfaceOrientationMaskLandscapeLeft; break;
        case UIInterfaceOrientationLandscapeRight: _orientationMask = UIInterfaceOrientationMaskLandscapeRight; break;
        default: _orientationMask = window.rootViewController.supportedInterfaceOrientations; break;
    }
    if (!_orientationMask) _orientationMask = [super supportedInterfaceOrientations];
    return self;
}

- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return _orientationMask; }
- (BOOL)shouldAutorotate { return NO; }
@end

static UIInterfaceOrientationMask (^sg_answer)(UIWindow *);
static UIInterfaceOrientationMask (*sg_origOrientations)(id, SEL, UIApplication *, UIWindow *);

static UIInterfaceOrientationMask orientationsFor(id self, SEL _cmd, UIApplication *application, UIWindow *window) {
    // A dropdown over the sideways player must agree with the scene too. The existing app/player
    // policy still answers for every other window, and is unchanged when the dropdown goes away.
    if ([window.rootViewController isKindOfClass:SGRDropdownRootController.class])
        return window.rootViewController.supportedInterfaceOrientations;
    UIInterfaceOrientationMask mask = sg_answer(window);
    if (mask) return mask;
    return sg_origOrientations ? sg_origOrientations(self, _cmd, application, window) : UIInterfaceOrientationMaskPortrait;
}

void SGRAnswerOrientations(UIInterfaceOrientationMask (^answer)(UIWindow *)) {
    sg_answer = answer;
    Class delegate = [UIApplication.sharedApplication.delegate class];
    SEL selector = @selector(application:supportedInterfaceOrientationsForWindow:);
    Method method = class_getInstanceMethod(delegate, selector);
    if (method) sg_origOrientations = (void *)method_setImplementation(method, (IMP)orientationsFor);
    else class_addMethod(delegate, selector, (IMP)orientationsFor, "Q@:@@");
    SGLog(@"redesign: orientation answers for %@ (%@)", NSStringFromClass(delegate), method ? @"its own answer kept" : @"portrait otherwise");
}
