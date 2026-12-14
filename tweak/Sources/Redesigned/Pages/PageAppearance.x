// Redesign: the blur Spotify draws behind the bar of its navigation stacks is kept off where a page asks
// (SGRSyncBarBlur). A dressed page took it off only from its own first layout pass, which a page whose bar had not
// been built yet missed, so a tinted header showed for a moment on Recents, Listening stats, Your Premium and the rest, and came back when the app was left and entered again.
// It is now settled as a page is pushed or popped, on every pass of the stack and as the app comes to the front.
// Threading: main thread only.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Pages.h"

// The window tracks the active header. Motion runs on the page's existing
// controls and material, so Spotify keeps drawing and handling its own actions.
#import "Settings/SGPage.h"
static char kHeaderMorphKey, kHeaderControlsKey, kLocalHeaderKey, kHeaderRetiringKey;
static const NSTimeInterval kHeaderSpringDuration = 0.34;
static const CGFloat kHeaderStiffness = 440, kHeaderDamping = 31;

@interface SGRHeaderControls : NSObject
@property(nonatomic, weak) UIView *back;
@property(nonatomic, strong) NSPointerArray *trailing;
@property(nonatomic, weak) UIView *group;
@end
@implementation SGRHeaderControls
@end

@interface SGRHeaderPose : NSObject
@property(nonatomic, weak) UIView *view;
@property(nonatomic) CGRect frame;
@end
@implementation SGRHeaderPose
@end

@interface SGRHeaderHostState : NSObject
@property(nonatomic, weak) UIView *page;
@property(nonatomic, strong) SGRHeaderPose *back;
@property(nonatomic, copy) NSArray<SGRHeaderPose *> *trailing;
@property(nonatomic, strong) SGRHeaderPose *surface;
@end
@implementation SGRHeaderHostState
@end

static BOOL headerMorphOn(void) { return SGRedesignedUI() && SGBelowiOS26(); }
static CGFloat headerVisibleAlpha(UIView *view, UIView *page) {
    if (!view) return 0;
    CGFloat alpha = 1;
    for (UIView *v = view; v && v != page; v = v.superview) {
        if (v.hidden) return 0;
        alpha *= v.alpha;
    }
    return alpha;
}
static BOOL liveHeaderButton(SGRMirrorButton *button) {
    return button && button.source && !button.hidden && button.alpha > 0.01 && button.bounds.size.width > 1;
}
static BOOL headerPageAbove(UIView *candidate, UIView *other, UIView *root) {
    if (!other) return YES;
    if ([candidate isDescendantOfView:other]) return YES;
    if ([other isDescendantOfView:candidate]) return NO;
    UIView *a = candidate, *b = other;
    for (UIView *parent = a.superview; parent && a != root; a = parent, parent = a.superview) {
        if (![other isDescendantOfView:parent]) continue;
        while (b.superview && b.superview != parent) b = b.superview;
        if (b.superview != parent) return NO;
        return [parent.subviews indexOfObjectIdenticalTo:a] > [parent.subviews indexOfObjectIdenticalTo:b];
    }
    return NO;
}
static SGRHeaderHostState *emptyHeaderState(UIView *page) {
    SGRHeaderHostState *state = [SGRHeaderHostState new];
    state.page = page;
    state.trailing = @[];
    return state;
}

// View.window alone is insufficient: inactive tabs and offscreen fragments
// often stay mounted. Never use them as a source of active controls.
static BOOL headerRootVisible(UIView *view, UIWindow *window) {
    if (!view || view.window != window || headerVisibleAlpha(view, window) < 0.01) return NO;
    CGRect r = [view convertRect:view.bounds toView:window];
    CGRect intersection = CGRectIntersection(r, window.bounds);
    if (CGRectIsNull(intersection) || CGRectIsEmpty(intersection)) return NO;
    return CGRectGetWidth(intersection) >= MIN(CGRectGetWidth(r), CGRectGetWidth(window.bounds))*0.5 &&
           CGRectGetHeight(intersection) >= MIN(CGRectGetHeight(r), CGRectGetHeight(window.bounds))*0.5;
}

static BOOL headerFragmentVisible(UIView *page, UIView *root) {
    if (!page || !root || headerVisibleAlpha(page,root) < 0.01) return NO;
    CGRect r = [page convertRect:page.bounds toView:root];
    CGRect intersection = CGRectIntersection(r, root.bounds);
    return !CGRectIsNull(intersection) && !CGRectIsEmpty(intersection) &&
        CGRectGetWidth(intersection) >= MIN(CGRectGetWidth(r),CGRectGetWidth(root.bounds))*0.5 &&
        CGRectGetHeight(intersection) >= MIN(CGRectGetHeight(r),CGRectGetHeight(root.bounds))*0.5;
}

static SGRHeaderPose *headerPose(UIView *view, UIView *root) {
    if (!view) return nil;
    SGRHeaderPose *pose = [SGRHeaderPose new];
    pose.view = view;
    pose.frame = [view convertRect:view.bounds toView:root];
    return pose;
}

static void delayHeaderAnimation(CAAnimation *animation, CALayer *layer, NSTimeInterval delay) {
    if (delay <= 0) return;
    animation.beginTime = [layer convertTime:CACurrentMediaTime() fromLayer:nil] + delay;
    animation.fillMode = kCAFillModeBackwards;
}

static void headerSpring(CALayer *layer, NSString *path, CGFloat offset, NSTimeInterval delay) {
    if (fabs(offset) < 0.005) return;
    CASpringAnimation *spring = [CASpringAnimation animationWithKeyPath:path];
    spring.mass = 1;
    spring.stiffness = kHeaderStiffness;
    spring.damping = kHeaderDamping;
    spring.duration = kHeaderSpringDuration;
    spring.additive = YES;
    spring.fromValue = @(offset);
    spring.toValue = @0;
    delayHeaderAnimation(spring, layer, delay);
    [layer addAnimation:spring forKey:[@"SGRHeaderSpring." stringByAppendingString:path]];
}

// The glyph's own layer keeps its image, tint and dimensions. In particular,
// a photo is never replaced with an icon while its button changes position.
static void headerReveal(UIView *control, NSTimeInterval delay) {
    UIView *ink = SGFirstView(control, ^BOOL(UIView *view) {
        return [view isKindOfClass:UIImageView.class] && ((UIImageView *)view).image &&
            headerVisibleAlpha(view, control) > 0.01;
    });
    CALayer *layer = (ink ?: control).layer;
    CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
    fade.fromValue = @(layer.opacity * 0.25);
    fade.toValue = @(layer.opacity);
    fade.duration = kHeaderSpringDuration * 0.72;
    fade.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    delayHeaderAnimation(fade, layer, delay);
    [layer addAnimation:fade forKey:@"SGRHeaderReveal"];
    if (!ink || layer.filters.count || SGRReduceTransparency()) return;

    id blur = SGFilterOfType(@"gaussianBlur");
    if (!blur) return;
    [blur setValue:@0 forKey:@"inputRadius"];
    NSArray *filters = @[blur];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    layer.filters = filters;
    CABasicAnimation *soften = [CABasicAnimation animationWithKeyPath:@"filters.gaussianBlur.inputRadius"];
    soften.fromValue = @3;
    soften.toValue = @0;
    soften.duration = fade.duration;
    soften.timingFunction = fade.timingFunction;
    __weak CALayer *weakLayer = layer;
    [CATransaction setCompletionBlock:^{
        CALayer *layer = weakLayer;
        if ([layer.filters isEqualToArray:filters]) layer.filters = nil;
    }];
    delayHeaderAnimation(soften, layer, delay);
    [layer addAnimation:soften forKey:@"SGRHeaderFocus"];
    [CATransaction commit];
}

static CGFloat moveHeaderControl(SGRHeaderPose *from, SGRHeaderPose *to, CGFloat collapsedX, NSTimeInterval delay) {
    UIView *view = to.view;
    if (!view) return 0;
    CGRect start = from.frame, end = to.frame;
    CGFloat dx = from ? CGRectGetMidX(start) - CGRectGetMidX(end) : collapsedX;
    CGFloat dy = from ? CGRectGetMidY(start) - CGRectGetMidY(end) : 0;
    // The parent navigation transition remains responsible for page movement.
    // Only the small relative shift between header positions belongs here.
    dx = MAX(-52, MIN(52, dx));
    headerSpring(view.layer, @"position.x", dx, delay);
    headerSpring(view.layer, @"position.y", MAX(-18, MIN(18, dy)), delay);
    if (from.view != view) headerReveal(view, delay);
    return dx;
}

@interface SGRHeaderSurfaceMotion : NSObject
@property(nonatomic, weak) UIView *view;
@property(nonatomic, strong) CADisplayLink *link;
@property(nonatomic) CGRect bounds, appliedBounds;
@property(nonatomic) CGPoint center, appliedCenter;
@property(nonatomic) CGFloat widthDelta, edgeDelta;
@property(nonatomic) CFTimeInterval start;
- (void)startOn:(UIView *)view widthDelta:(CGFloat)widthDelta edgeDelta:(CGFloat)edgeDelta delay:(NSTimeInterval)delay;
- (void)stop;
@end

@implementation SGRHeaderSurfaceMotion
- (void)startOn:(UIView *)view widthDelta:(CGFloat)widthDelta edgeDelta:(CGFloat)edgeDelta delay:(NSTimeInterval)delay {
    self.view = view;
    self.bounds = self.appliedBounds = view.bounds;
    self.center = self.appliedCenter = view.center;
    self.widthDelta = widthDelta;
    self.edgeDelta = edgeDelta;
    self.start = CACurrentMediaTime() + delay;
    self.link = [CADisplayLink displayLinkWithTarget:self selector:@selector(step:)];
    [self applyAt:0];
    [self.link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}
- (void)applyAt:(CFTimeInterval)time {
    UIView *view = self.view;
    // The width follows the same unit-mass spring as the action positions.
    CGFloat decay = kHeaderDamping / 2;
    CGFloat frequency = sqrt(kHeaderStiffness - decay * decay);
    CGFloat remaining = exp(-decay * time) * (cos(frequency * time) + decay / frequency * sin(frequency * time));
    CGRect bounds = self.bounds;
    bounds.size.width = MAX(bounds.size.height, bounds.size.width + self.widthDelta * remaining);
    CGPoint center = self.center;
    center.x += self.edgeDelta * remaining - (bounds.size.width - self.bounds.size.width) / 2;
    self.appliedBounds = bounds;
    self.appliedCenter = center;
    [UIView performWithoutAnimation:^{
        view.bounds = bounds;
        view.center = center;
        [view layoutIfNeeded];
    }];
}
- (void)step:(CADisplayLink *)link {
    UIView *view = self.view;
    CFTimeInterval time = link.targetTimestamp - self.start;
    if (!view.window || time >= kHeaderSpringDuration ||
        !CGRectEqualToRect(view.bounds, self.appliedBounds) || !CGPointEqualToPoint(view.center, self.appliedCenter)) {
        [self stop];
        return;
    }
    if (time > 0) [self applyAt:time];
}
- (void)stop {
    [self.link invalidate];
    self.link = nil;
    UIView *view = self.view;
    self.view = nil;
    if (!view || !CGRectEqualToRect(view.bounds, self.appliedBounds) || !CGPointEqualToPoint(view.center, self.appliedCenter)) return;
    [UIView performWithoutAnimation:^{
        view.bounds = self.bounds;
        view.center = self.center;
        [view layoutIfNeeded];
    }];
}
@end

static SGRHeaderHostState *headerHostState(UIView *page, UIWindow *window) {
    if (!page.window || page.window != window || page.hidden || page.alpha < 0.01 ||
        page.bounds.size.width < window.bounds.size.width * 0.5) return nil;
    SGRHeaderControls *controls = objc_getAssociatedObject(page, &kHeaderControlsKey);
    UIView *back = controls.back;
    UIView *holder = controls.group;
    NSMutableArray<UIView *> *right = [NSMutableArray array];
    if (controls) {
        if (headerVisibleAlpha(back,page) < 0.01 || CGRectIsEmpty(back.bounds) || (back && ![back isDescendantOfView:page])) back = nil;
        for (UIView *view in controls.trailing.allObjects)
            if (view.window == page.window && !CGRectIsEmpty(view.bounds) && headerVisibleAlpha(view,page) > 0.01 && [view isDescendantOfView:page])
                [right addObject:view];
        if (headerVisibleAlpha(holder,page) < 0.01 || CGRectIsEmpty(holder.bounds) || (holder && ![holder isDescendantOfView:page])) holder = nil;
    } else {
        SGRMirrorButton *pinnedBack = SGRPinnedBackIn(page);
        if (pinnedBack.superview == page && liveHeaderButton(pinnedBack)) back = pinnedBack;
        for (UIView *view in page.subviews) {
            if (SGRPinnedHeaderTrailing(view) && liveHeaderButton((SGRMirrorButton *)view)) [right addObject:view];
        }
    }
    if (!back && !right.count) return controls ? emptyHeaderState(page) : nil;
    [right sortUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
        return [@(CGRectGetMidX(SGFrameIn(b, page))) compare:@(CGRectGetMidX(SGFrameIn(a, page)))];
    }];

    SGRHeaderHostState *state = emptyHeaderState(page);
    // Page coordinates discard the parent navigation slide. The geometry
    // still includes the header fragment's actual insets and control spacing.
    state.back = headerPose(back, page);
    NSMutableArray *poses = [NSMutableArray arrayWithCapacity:right.count];
    for (UIView *control in right) [poses addObject:headerPose(control, page)];
    state.trailing = poses;
    UIView *surface = SGRExistingGlassInside(holder) ?: SGRExistingGlassInside(right.firstObject);
    state.surface = headerPose(surface, page);
    return state;
}

@interface SGRHeaderMorphCoordinator : NSObject
@property(nonatomic, weak) UIWindow *window;
@property(nonatomic, weak) UINavigationController *navigation;
@property(nonatomic, strong) NSHashTable<UINavigationController *> *stacks;
@property(nonatomic, strong) NSHashTable<UIView *> *localPages;
@property(nonatomic, strong) NSHashTable<UIView *> *playerRoots;
@property(nonatomic) NSUInteger routeGeneration;
@property(nonatomic, weak) UIView *localRoot;
@property(nonatomic, strong) NSHashTable<UIView *> *pages;
@property(nonatomic, strong) SGRHeaderHostState *current;
@property(nonatomic, strong) SGRHeaderHostState *lastPopulated;
@property(nonatomic, strong) SGRHeaderSurfaceMotion *surfaceMotion;
@property(nonatomic, weak) id<UIViewControllerTransitionCoordinator> handled;
@property(nonatomic, weak) UIViewController *transitionTarget;
@property(nonatomic) BOOL refreshing, scheduled;

- (void)refresh;
- (void)resolveActiveRoute;
- (void)schedule;
@end
@implementation SGRHeaderMorphCoordinator
- (instancetype)init {
    if (!(self = [super init])) return nil;
    _pages = [NSHashTable weakObjectsHashTable];
    _stacks = [NSHashTable weakObjectsHashTable];
    _localPages = [NSHashTable weakObjectsHashTable];
    _playerRoots = [NSHashTable weakObjectsHashTable];
    return self;
}
- (SGRHeaderHostState *)stateFor:(UIViewController *)controller {
    UIView *view = controller.viewIfLoaded;
    if (!view || [controller isKindOfClass:SGPage.class]) return emptyHeaderState(view);
    SGRHeaderHostState *best = nil;
    BOOL bestExplicit = NO;
    for (UIView *page in self.pages.allObjects) {
        if (page != view && ![page isDescendantOfView:view]) continue;
        if (!headerFragmentVisible(page,view)) continue;
        BOOL explicit = objc_getAssociatedObject(page, &kHeaderControlsKey) != nil;
        if (best) {
            BOOL nested = [page isDescendantOfView:best.page] || [best.page isDescendantOfView:page];
            // Across siblings, stacking order wins over size and old registration.
            if (!nested && !headerPageAbove(page,best.page,view)) continue;
            if (nested && bestExplicit && !explicit) continue;
            if (nested && bestExplicit == explicit && !headerPageAbove(page,best.page,view)) continue;
        }
        SGRHeaderHostState *candidate = headerHostState(page, self.window);
        if (!candidate && (explicit || (page.bounds.size.width >= view.bounds.size.width*0.8 &&
            page.bounds.size.height >= view.bounds.size.height*0.5))) candidate = emptyHeaderState(page);
        if (candidate) { best = candidate; bestExplicit = explicit; }
    }
    return best ?: headerHostState(view,self.window) ?: emptyHeaderState(view);
}
- (SGRHeaderHostState *)stateForPlayerRoot:(UIView *)root {
    SGRHeaderHostState *best = nil;
    for (UIView *row in self.localPages.allObjects) {
        if (row != root && ![row isDescendantOfView:root]) continue;
        if ([objc_getAssociatedObject(row,&kHeaderRetiringKey) boolValue] || !headerFragmentVisible(row,root)) continue;
        SGRHeaderHostState *candidate = headerHostState(row,self.window);
        if (!candidate) continue;
        if (!best || headerPageAbove(row,best.page,root)) best = candidate;
    }
    // Lyrics-only, a loading header and player modes without actions all
    // remain in the player route. They must never reveal the Library toolbar.
    return best ?: emptyHeaderState(root);
}
- (void)applyState:(SGRHeaderHostState *)state animated:(BOOL)animated delay:(NSTimeInterval)delay {
    SGRHeaderHostState *previous = self.current;
    if (state.surface.view && state.surface.view == self.surfaceMotion.view) state.surface.frame = previous.surface.frame;
    self.current = state;
    if (!state.back && !state.trailing.count) return;
    SGRHeaderHostState *source = self.lastPopulated;
    self.lastPopulated = state;
    if (!source || !animated || SGRReduceMotion()) return;
    BOOL changed = previous.page != state.page || previous.back.view != state.back.view ||
        previous.trailing.count != state.trailing.count || previous.surface.view != state.surface.view ||
        fabs(CGRectGetWidth(previous.surface.frame) - CGRectGetWidth(state.surface.frame)) >= 1;
    for (NSUInteger i = 0; !changed && i < state.trailing.count; i++) {
        changed = previous.trailing[i].view != state.trailing[i].view;
    }
    if (!changed) return;
    [self.surfaceMotion stop];
    UIView *outer = state.trailing.firstObject.view;
    if (SGRGlassGroupMenuOpen(outer)) return;

    moveHeaderControl(source.back, state.back, -12, delay);
    CGFloat surfaceOffset = 0;
    for (NSUInteger i = 0; i < state.trailing.count; i++) {
        SGRHeaderPose *from = i < source.trailing.count ? source.trailing[i] : nil;
        CGFloat offset = moveHeaderControl(from, state.trailing[i], i ? 22 : 12, delay);
        if (!i && [state.surface.view isDescendantOfView:outer]) surfaceOffset = offset;
    }
    // A Spotify page can mount its real controls after its loading screen.
    // Keep the earlier geometry so the first real capsule still has a source.
    UIView *surface = state.surface.view;
    if (surface && source.surface) {
        CGRect from = source.surface.frame, to = state.surface.frame;
        CGFloat widthDelta = CGRectGetWidth(from) - CGRectGetWidth(to);
        CGFloat edgeDelta = CGRectGetMaxX(from) - CGRectGetMaxX(to);
        if (fabs(widthDelta) >= 1) {
            self.surfaceMotion = [SGRHeaderSurfaceMotion new];
            [self.surfaceMotion startOn:surface widthDelta:widthDelta
                               edgeDelta:MAX(-52, MIN(52, edgeDelta)) - surfaceOffset delay:delay];
        }
    }
}

// A presented modal owns its route and the underlying controls stay in place.
- (BOOL)routeCovered:(UIView *)route {
    for (UIResponder *r = route; r; r = r.nextResponder) {
        if (![r isKindOfClass:UIViewController.class]) continue;
        UIViewController *presented = ((UIViewController *)r).presentedViewController;
        UIView *v = presented.viewIfLoaded;
        if (v.window == self.window && route != v && ![route isDescendantOfView:v] &&
            !presented.isBeingDismissed) return YES;
    }
    return NO;
}
- (void)refresh {
    if (self.refreshing) { [self schedule]; return; }
    self.refreshing = YES;
    @try { [self resolveActiveRoute]; }
    @finally { self.refreshing = NO; }
}
- (void)resolveActiveRoute {
    UIWindow *window = self.window;
    if (!headerMorphOn() || !window) {
        [self.surfaceMotion stop];
        self.current = nil; self.lastPopulated = nil;
        return;
    }
    UIView *root = nil;
    UINavigationController *navigation = nil;
    UIView *local = nil;
    for (UINavigationController *candidate in self.stacks.allObjects) {
        UIView *v = candidate.viewIfLoaded;
        if (!headerRootVisible(v,window)) continue;
        if ([self routeCovered:v]) continue;
        if ([objc_getAssociatedObject(candidate,&kHeaderRetiringKey) boolValue]) continue;
        // Compact presented sheets have their own chrome and coordinates.
        CGRect windowFrame = [v convertRect:v.bounds toView:window];
        if (SGRSheetPaneOf(v) || (candidate.presentingViewController &&
            CGRectGetMinY(windowFrame) > 24 && CGRectGetHeight(windowFrame) < CGRectGetHeight(window.bounds)-24)) {
            continue;
        }
        if (!root || headerPageAbove(v,root,window)) { root = v; navigation = candidate; }
    }
    for (UIView *candidate in self.playerRoots.allObjects) {
        if (!headerRootVisible(candidate,window)) continue;
        if ([self routeCovered:candidate]) continue;
        if ([objc_getAssociatedObject(candidate,&kHeaderRetiringKey) boolValue]) continue;
        if (!root || headerPageAbove(candidate,root,window)) { root = candidate; local = candidate; navigation = nil; }
    }
    for (UIView *candidate in self.localPages.allObjects) {
        BOOL belongsToPlayer = NO;
        for (UIView *player in self.playerRoots.allObjects) {
            if ([candidate isDescendantOfView:player]) { belongsToPlayer = YES; break; }
        }
        if (belongsToPlayer || !headerRootVisible(candidate,window)) continue;
        if ([self routeCovered:candidate]) continue;
        if ([objc_getAssociatedObject(candidate,&kHeaderRetiringKey) boolValue]) continue;
        if (!root || headerPageAbove(candidate,root,window)) { root = candidate; local = candidate; navigation = nil; }
    }
    BOOL ownerChanged = self.navigation != navigation || self.localRoot != local;
    if (ownerChanged) {
        ++self.routeGeneration;
        self.handled = nil; self.transitionTarget = nil;
        self.navigation = navigation; self.localRoot = local;
    }
    if (!root) {
        [self.surfaceMotion stop];
        self.current = nil; self.lastPopulated = nil;
        return;
    }
    id<UIViewControllerTransitionCoordinator> transition = navigation.transitionCoordinator;
    if (transition && transition.isAnimated && self.handled != transition) {
        UIViewController *from = [transition viewControllerForKey:UITransitionContextFromViewControllerKey];
        UIViewController *to = [transition viewControllerForKey:UITransitionContextToViewControllerKey];
        if (from && to && from != to && (to.navigationController == navigation || from.navigationController == navigation)) {
            self.handled = transition;
            self.transitionTarget = to;
            NSUInteger generation = self.routeGeneration;
            __weak typeof(self) weakSelf = self;
            __weak id<UIViewControllerTransitionCoordinator> weakTransition = transition;
            BOOL registered = [transition animateAlongsideTransition:nil completion:^(__unused id<UIViewControllerTransitionCoordinatorContext> context) {
                typeof(self) self = weakSelf;
                if (!self || self.routeGeneration != generation || self.handled != weakTransition) return;
                self.transitionTarget = nil;
                [self refresh]; [self schedule];
            }];
            if (!registered) { self.transitionTarget = nil; }
        }
    }
    SGRHeaderHostState *state = local ? [self stateForPlayerRoot:local] :
        [self stateFor:(self.transitionTarget ?: navigation.topViewController)];
    if ([navigation.topViewController isKindOfClass:SGPage.class]) self.lastPopulated = nil;
    // On pop, Spotify's departing page still covers the returning header.
    // Time the first sharp frame for when the trailing controls are exposed.
    UIViewController *departing = [transition viewControllerForKey:UITransitionContextFromViewControllerKey];
    BOOL popping = transition.isAnimated && departing && ![navigation.viewControllers containsObject:departing];
    [self applyState:state animated:!transition.isInteractive delay:popping ? 0.11 : 0];
}
- (void)schedule {
    if (self.scheduled) return;
    self.scheduled = YES;
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        typeof(self) self = weakSelf;
        self.scheduled = NO;
        [self refresh];
    });
}
@end

static SGRHeaderMorphCoordinator *windowHeaderCoordinator(UIWindow *window) {
    if (!window || !headerMorphOn()) return nil;
    SGRHeaderMorphCoordinator *coordinator = objc_getAssociatedObject(window,&kHeaderMorphKey);
    if (!coordinator) {
        coordinator = [SGRHeaderMorphCoordinator new]; coordinator.window = window;
        objc_setAssociatedObject(window,&kHeaderMorphKey,coordinator,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return coordinator;
}
static SGRHeaderMorphCoordinator *headerCoordinator(UINavigationController *navigation) {
    SGRHeaderMorphCoordinator *coordinator = windowHeaderCoordinator(navigation.viewIfLoaded.window);
    if (navigation) [coordinator.stacks addObject:navigation];
    return coordinator;
}
void SGRHeaderHostRefreshPlayerRoute(UIView *page) {
    if (!page || !headerMorphOn()) return;
    SGRHeaderMorphCoordinator *coordinator = windowHeaderCoordinator(page.window);
    [coordinator.playerRoots addObject:page]; [coordinator schedule];
}
void SGRHeaderHostSetPlayerRoute(UIView *page, BOOL active) {
    if (!page || !headerMorphOn()) return;
    objc_setAssociatedObject(page,&kHeaderRetiringKey,active ? nil : @YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    SGRHeaderHostRefreshPlayerRoute(page);
}
void SGRHeaderHostBeginLocalControls(UIView *page) {
    if (!page || !headerMorphOn()) return;
    objc_setAssociatedObject(page,&kLocalHeaderKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(page,&kHeaderRetiringKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    SGRHeaderMorphCoordinator *coordinator = windowHeaderCoordinator(page.window);
    [coordinator.localPages addObject:page]; [coordinator schedule];
}
void SGRHeaderHostRetireLocalControls(UIView *page) {
    if (!page || !headerMorphOn()) return;
    objc_setAssociatedObject(page,&kHeaderRetiringKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [windowHeaderCoordinator(page.window) schedule];
}
void SGRHeaderHostEndLocalControls(UIView *page) {
    if (!page || !headerMorphOn()) return;
    SGRHeaderMorphCoordinator *coordinator = windowHeaderCoordinator(page.window);
    [coordinator.localPages removeObject:page]; [coordinator schedule];
}
void SGRHeaderHostSetLocalControls(UIView *page, UIView *back, NSArray<UIView *> *trailing) {
    if (!page || !headerMorphOn()) return;
    objc_setAssociatedObject(page,&kLocalHeaderKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [windowHeaderCoordinator(page.window).localPages addObject:page];
    SGRHeaderHostSetControls(page, back, trailing, nil);
}
void SGRHeaderHostSetControls(UIView *page, UIView *back, NSArray<UIView *> *trailing, UIView *group) {
    if (!page || !headerMorphOn()) return;
    SGRHeaderControls *controls = objc_getAssociatedObject(page, &kHeaderControlsKey);
    if (controls.back == back && controls.group == group && [controls.trailing.allObjects isEqualToArray:trailing]) {
        SGRHeaderHostRefreshForPage(page);
        return;
    }
    if (!controls) controls = [SGRHeaderControls new];
    controls.back = back;
    controls.group = group;
    controls.trailing = [NSPointerArray weakObjectsPointerArray];
    for (UIView *view in trailing) [controls.trailing addPointer:(__bridge void *)view];
    objc_setAssociatedObject(page, &kHeaderControlsKey, controls, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    SGRHeaderHostRefreshForPage(page);
}

void SGRHeaderHostRefreshForPage(UIView *page) {
    if (!page || !headerMorphOn()) return;
    SGRHeaderMorphCoordinator *coordinator = windowHeaderCoordinator(page.window);
    if ([objc_getAssociatedObject(page,&kLocalHeaderKey) boolValue]) [coordinator.localPages addObject:page];
    else {
        UINavigationController *navigation = SGRNavigationOf(page);
        if (navigation) [coordinator.stacks addObject:navigation];
    }
    [coordinator.pages addObject:page];
    [coordinator schedule];
}
static void tryHeaderMorph(UINavigationController *navigation) { [headerCoordinator(navigation) schedule]; }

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
    objc_setAssociatedObject(self,&kHeaderRetiringKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    %orig;
    keepStack((UINavigationController *)self);
}

- (void)viewWillDisappear:(BOOL)animated {
    objc_setAssociatedObject(self,&kHeaderRetiringKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    SGRHeaderMorphCoordinator *morph = headerCoordinator((UINavigationController *)self);
    %orig;
    [morph schedule];
}
- (void)viewDidDisappear:(BOOL)animated {
    %orig;
    [headerCoordinator((UINavigationController *)self) schedule];
}
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    objc_setAssociatedObject(self,&kHeaderRetiringKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    keepStack((UINavigationController *)self);
}

- (void)viewDidLayoutSubviews {
    %orig;
    keepStack((UINavigationController *)self);
}

// The top page changes inside these, before anything is drawn.
- (void)pushViewController:(UIViewController *)controller animated:(BOOL)animated {
    UINavigationController *navigation = (UINavigationController *)self;
    SGRHeaderMorphCoordinator *morph = headerCoordinator(navigation);
    %orig;
    SGRSyncBarBlur(navigation);
    [morph refresh]; [morph schedule];
}

- (UIViewController *)popViewControllerAnimated:(BOOL)animated {
    UIViewController *popped = %orig;
    SGRSyncBarBlur((UINavigationController *)self);
    SGRHeaderMorphCoordinator *morph = headerCoordinator((UINavigationController *)self);
    [morph refresh]; [morph schedule];
    return popped;
}

- (void)setViewControllers:(NSArray<UIViewController *> *)controllers animated:(BOOL)animated {
    %orig;
    SGRSyncBarBlur((UINavigationController *)self);
    SGRHeaderMorphCoordinator *morph = headerCoordinator((UINavigationController *)self);
    [morph refresh]; [morph schedule];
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
    // From iOS 26 no page asks for the blur off, so SGRSyncBarBlur changes nothing there.
    if (!SGRedesignedUI() || !SGBelowiOS26()) return;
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
