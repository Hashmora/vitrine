// Redesign: the blur Spotify draws behind the bar of its navigation stacks is kept off where a page asks
// (SGRSyncBarBlur). A dressed page took it off only from its own first layout pass, which a page whose bar had not
// been built yet missed, so a tinted header showed for a moment on Recents, Listening stats, Your Premium and the rest, and came back when the app was left and entered again.
// It is now settled as a page is pushed or popped, on every pass of the stack and as the app comes to the front.
// Threading: main thread only.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Pages.h"

// Opt-in visual prototype: one reusable trailing pane per navigation stack. During a supported
// transition the native page controls remain their owners; only their rendering is substituted.
// Unsupported, not-yet-laid-out or separately spaced buttons use the existing page transition.
static char kHeaderMorphKey, kHeaderMorphGlassKey, kHeaderMorphDimKey;
static NSString *const kHeaderMorphOpacity = @"sgr.header.morph.opacity";
@interface SGRHeaderMorphState : NSObject
@property (nonatomic) CGRect frame;
@property (nonatomic, strong) NSArray<UIView *> *originals;
@property (nonatomic, strong) UIView *glyphs;
@end
@implementation SGRHeaderMorphState
@end

static SGRHeaderMorphState *headerMorphState(UIView *page, UIView *host) {
    if (!page.window || page.window != host.window || fabs(page.bounds.size.width - host.bounds.size.width) > 2) return nil;
    NSMutableArray<SGRMirrorButton *> *buttons = [NSMutableArray array];
    UIView *holder = nil;
    for (UIView *view in page.subviews) {
        if (view.hidden || view.alpha < 0.99) continue;
        if (SGRPinnedHeaderTrailing(view)) [buttons addObject:(SGRMirrorButton *)view];
        if ([view.accessibilityIdentifier isEqualToString:@"Vitrine.PlaylistTrailingGroup"]) holder = view;
    }
    if (buttons.count < 1 || buttons.count > 2) return nil;
    CGRect box = CGRectNull;
    for (SGRMirrorButton *button in buttons) {
        if (button.sharedGlass && !holder) return nil;
        if (buttons.count > 1 && !button.sharedGlass) return nil;
        box = CGRectUnion(box, button.frame);
    }
    if (fabs(box.size.height - SGRGlassCircleSize) > 1 || fabs(box.size.width - buttons.count * SGRGlassCircleSize) > 2) return nil;
    if (buttons.firstObject.sharedGlass && (!holder || !CGRectEqualToRect(holder.frame, box))) return nil;
    UIView *glyphs = [[UIView alloc] initWithFrame:(CGRect){CGPointZero, box.size}];
    glyphs.userInteractionEnabled = NO;
    for (SGRMirrorButton *button in buttons) {
        UIImageView *glyph = SGRPinnedHeaderGlyph(button);
        if (!glyph) return nil;
        glyph.frame = CGRectOffset(glyph.frame, button.frame.origin.x - box.origin.x, button.frame.origin.y - box.origin.y);
        [glyphs addSubview:glyph];
    }
    CGFloat inset = CGRectGetMaxX(page.bounds) - CGRectGetMaxX(box);
    CGFloat y = [host convertPoint:CGPointMake(0, host.window.safeAreaInsets.top) fromView:host.window].y;
    SGRHeaderMorphState *state = [SGRHeaderMorphState new];
    state.frame = CGRectMake(CGRectGetMaxX(host.bounds) - inset - box.size.width, y, box.size.width, box.size.height);
    state.glyphs = glyphs;
    NSMutableArray *originals = [buttons mutableCopy];
    if (buttons.firstObject.sharedGlass) [originals addObject:holder];
    state.originals = originals;
    return state;
}

@interface SGRHeaderMorphCoordinator : NSObject
@property (nonatomic, strong) UIView *pane;
@property (nonatomic, weak) id<UIViewControllerTransitionCoordinator> handled;
@property (nonatomic) BOOL running;
- (void)tryTransition:(UINavigationController *)navigation;
@end
@implementation SGRHeaderMorphCoordinator
- (void)tryTransition:(UINavigationController *)navigation {
    id<UIViewControllerTransitionCoordinator> transition = navigation.transitionCoordinator;
    if (!transition || self.running || self.handled == transition || !transition.isAnimated) return;
    UIViewController *from = [transition viewControllerForKey:UITransitionContextFromViewControllerKey];
    UIViewController *to = [transition viewControllerForKey:UITransitionContextToViewControllerKey];
    if (!from || !to || from == to || to.navigationController != navigation) return;
    UIView *host = navigation.viewIfLoaded;
    SGRHeaderMorphState *a = headerMorphState(from.viewIfLoaded, host);
    SGRHeaderMorphState *b = headerMorphState(to.viewIfLoaded, host);
    if (!a || !b) return;
    self.handled = transition;
    self.running = YES;
    if (!self.pane) {
        self.pane = [UIView new];
        self.pane.userInteractionEnabled = NO;
        self.pane.accessibilityElementsHidden = YES;
        self.pane.accessibilityIdentifier = @"Vitrine.ExperimentalHeaderMorph";
    }
    UIView *pane = self.pane;
    pane.frame = a.frame;
    [host addSubview:pane];
    UIView *glass = SGRGlassFillBox(pane, &kHeaderMorphGlassKey, NO);
    SGRDarkenGlass(glass, &kHeaderMorphDimKey, SGRGlassCircleSize / 2, SGRBarDim);
    [pane addSubview:a.glyphs];
    b.glyphs.frame = CGRectOffset(b.glyphs.frame, a.frame.size.width - b.frame.size.width, 0);
    b.glyphs.alpha = 0;
    [pane addSubview:b.glyphs];
    NSArray<UIView *> *originals = [a.originals arrayByAddingObjectsFromArray:b.originals];
    // Presentation-only hiding: page layout may keep writing alpha and the model must stay intact.
    for (UIView *view in originals) {
        CABasicAnimation *hide = [CABasicAnimation animationWithKeyPath:@"opacity"];
        hide.fromValue = @0;
        hide.toValue = @0;
        hide.duration = MAX(0.01, transition.transitionDuration);
        hide.fillMode = kCAFillModeBoth;
        hide.removedOnCompletion = NO;
        [view.layer addAnimation:hide forKey:kHeaderMorphOpacity];
    }
    void (^cleanup)(void) = ^{
        [a.glyphs removeFromSuperview];
        [b.glyphs removeFromSuperview];
        [pane removeFromSuperview];
        for (UIView *view in originals) [view.layer removeAnimationForKey:kHeaderMorphOpacity];
        self.running = NO;
    };
    BOOL registered = [transition animateAlongsideTransition:^(id<UIViewControllerTransitionCoordinatorContext> context) {
        pane.frame = b.frame;
        a.glyphs.frame = CGRectOffset(a.glyphs.frame, b.frame.size.width - a.frame.size.width, 0);
        a.glyphs.alpha = 0;
        b.glyphs.frame = (CGRect){CGPointZero, b.frame.size};
        b.glyphs.alpha = 1;
    } completion:^(id<UIViewControllerTransitionCoordinatorContext> context) { cleanup(); }];
    if (!registered) cleanup();
}
@end

static void tryHeaderMorph(UINavigationController *navigation) {
    if (!SGBelowiOS26() || !SGUseLegacyGlass() || SGRReduceMotion() ||
        ![NSUserDefaults.standardUserDefaults boolForKey:@"VitrineExperimentalHeaderMorph"] || !navigation.transitionCoordinator) return;
    SGRHeaderMorphCoordinator *coordinator = objc_getAssociatedObject(navigation, &kHeaderMorphKey);
    if (!coordinator) {
        coordinator = [SGRHeaderMorphCoordinator new];
        objc_setAssociatedObject(navigation, &kHeaderMorphKey, coordinator, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [coordinator tryTransition:navigation];
}

static NSHashTable<UINavigationController *> *sg_stacks;

static void keepStack(UINavigationController *navigation) {
    if (!sg_stacks) sg_stacks = [NSHashTable weakObjectsHashTable];
    [sg_stacks addObject:navigation];
    SGRSyncBarBlur(navigation);
    tryHeaderMorph(navigation);
}

static void syncAllStacks(void) {
    for (UINavigationController *navigation in sg_stacks.allObjects) SGRSyncBarBlur(navigation);
}

%hook SPNavigationController
- (void)viewDidLoad {
    %orig;
    keepStack((UINavigationController *)self);
}

- (void)viewWillAppear:(BOOL)animated {
    %orig;
    keepStack((UINavigationController *)self);
}

- (void)viewDidLayoutSubviews {
    %orig;
    keepStack((UINavigationController *)self);
}

// The top page changes inside these, before anything is drawn.
- (void)pushViewController:(UIViewController *)controller animated:(BOOL)animated {
    %orig;
    SGRSyncBarBlur((UINavigationController *)self);
}

- (UIViewController *)popViewControllerAnimated:(BOOL)animated {
    UIViewController *popped = %orig;
    SGRSyncBarBlur((UINavigationController *)self);
    return popped;
}

- (void)setViewControllers:(NSArray<UIViewController *> *)controllers animated:(BOOL)animated {
    %orig;
    SGRSyncBarBlur((UINavigationController *)self);
}
%end

// UIKit builds the bar's buttons and title while laying the content view out, after the bar's own pass: Spotify's
// controls are kept out of sight for a page that wants the redesign's bar from here (SGRSyncBarBlur), and the pages
// dressed from the bar are dressed (SGRObserveBarPasses).
static NSMutableArray<void (^)(UIView *)> *sg_barPasses;
static Class sg_barClass;

void SGRObserveBarPasses(void (^pass)(UIView *bar)) {
    if (!sg_barPasses) sg_barPasses = [NSMutableArray array];
    [sg_barPasses addObject:[pass copy]];
}

static void barLaidOut(UIView *bar) {
    UINavigationController *navigation = SGRNavigationOf(bar);
    if (navigation) { SGRSyncBarBlur(navigation); tryHeaderMorph(navigation); }
    if (!SGBelowiOS26()) return;
    for (void (^pass)(UIView *) in sg_barPasses) pass(bar);
}

%hook SPNavigationBar
- (void)layoutSubviews {
    %orig;
    barLaidOut((UIView *)self);
}
%end

%hook _UINavigationBarContentView
- (void)layoutSubviews {
    %orig;
    UIView *bar = ((UIView *)self).superview;
    if (sg_barClass && [bar isKindOfClass:sg_barClass]) barLaidOut(bar);
}
%end

%ctor {
    if (!SGRedesignedUI()) return;
    // Spotify 9.2.2 made the bar a Swift class.
    sg_barClass = NSClassFromString(@"SPNavigationBar") ?: SGRSwiftClass(@"ContainerUI_NavigationBarKit", @"SPNavigationBar");
    %init(SPNavigationBar = sg_barClass);
    SGRequireClasses(@[@"SPNavigationController", sg_barClass ? NSStringFromClass(sg_barClass) : @"SPNavigationBar",
                       @"_UINavigationBarContentView"]);
    // Spotify builds its blur again as the app comes back; it is settled at once and once more after its own pass.
    void (^comeback)(NSNotification *) = ^(NSNotification *note) {
        syncAllStacks();
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            syncAllStacks();
        });
    };
    for (NSNotificationName name in @[UIApplicationWillEnterForegroundNotification, UIApplicationDidBecomeActiveNotification]) {
        [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:NSOperationQueue.mainQueue usingBlock:comeback];
    }
}
