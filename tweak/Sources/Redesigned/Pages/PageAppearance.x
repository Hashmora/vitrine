// Redesign: the blur Spotify draws behind the bar of its navigation stacks is kept off where a page asks
// (SGRSyncBarBlur). A dressed page took it off only from its own first layout pass, which a page whose bar had not
// been built yet missed, so a tinted header showed for a moment on Recents, Listening stats, Your Premium and the rest, and came back when the app was left and entered again.
// It is now settled as a page is pushed or popped, on every pass of the stack and as the app comes to the front.
// Threading: main thread only.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Pages.h"

// A navigation stack owns the visible controls. Page mirrors remain the source of
// geometry, glyphs and actions (including Spotify's menu anchors), not the visible
// header. Unsupported pages and open menus temporarily use their existing controls.
#import "Redesigned/ContextMenu/SGRDropdownController.h"
#import "Redesigned/ContextMenu/ContextMenu.h"
static char kHeaderMorphKey, kHostGlassKey, kHostDimKey, kHostSortMorphGlassKey;
static NSString *const kHeaderMorphOpacity = @"sgr.header.host.opacity";

@interface SGRHeaderHostState : NSObject
@property(nonatomic, strong) NSArray *buttons; // back, outer right, inner right (NSNull for absent)
@property(nonatomic, strong) NSArray<UIView *> *originals;
@property(nonatomic, strong) NSArray<NSValue *> *frames;
@property(nonatomic) BOOL grouped;
@property(nonatomic, weak) UIView *page;
@property(nonatomic) BOOL playlistGroup;
@end
@implementation SGRHeaderHostState
@end

@interface SGRHeaderHostView : UIView
@end
@implementation SGRHeaderHostView
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    return hit == self ? nil : hit;
}
@end

@interface SGRHeaderHostSlot : UIControl
@property(nonatomic, weak) SGRMirrorButton *original;
@property(nonatomic, strong) UIImageView *glyph;
@property(nonatomic, strong) UIImageView *previousGlyph;
@end
@implementation SGRHeaderHostSlot
- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _previousGlyph = [UIImageView new];
    _previousGlyph.userInteractionEnabled = NO;
    _previousGlyph.contentMode = UIViewContentModeScaleAspectFit;
    _previousGlyph.alpha = 0;
    [self addSubview:_previousGlyph];
    _glyph = [UIImageView new];
    _glyph.userInteractionEnabled = NO;
    _glyph.contentMode = UIViewContentModeScaleAspectFit;
    [self addSubview:_glyph];
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    return self;
}
- (BOOL)accessibilityActivate {
    if (!self.enabled || !self.original) return NO;
    [self sendActionsForControlEvents:UIControlEventTouchUpInside];
    return YES;
}
@end

static BOOL headerHostOn(void) { return SGBelowiOS26() && SGUseLegacyGlass(); }
static BOOL liveHeaderButton(SGRMirrorButton *button) {
    return button && button.source && !button.hidden && button.alpha > 0.01 && button.bounds.size.width > 1;
}
static CGRect hostedFrame(UIView *button, UIView *host) {
    // Use page-local x, not the translated frame of an interactive push/pop.
    CGFloat y = [host convertPoint:CGPointMake(0, host.window.safeAreaInsets.top) fromView:host.window].y;
    return CGRectMake(CGRectGetMinX(button.frame), y, button.frame.size.width, button.frame.size.height);
}
static SGRHeaderHostState *headerHostState(UIView *page, UIView *host) {
    if (!page.window || page.window != host.window || fabs(page.bounds.size.width - host.bounds.size.width) > 2) return nil;
    SGRMirrorButton *back = SGRPinnedBackIn(page);
    if (back.superview != page || !liveHeaderButton(back)) back = nil;
    NSMutableArray<SGRMirrorButton *> *right = [NSMutableArray array];
    UIView *holder = nil;
    for (UIView *view in page.subviews) {
        if (SGRPinnedHeaderTrailing(view) && liveHeaderButton((SGRMirrorButton *)view)) [right addObject:(SGRMirrorButton *)view];
        if (!view.hidden && [view.accessibilityIdentifier isEqualToString:@"Vitrine.PlaylistTrailingGroup"]) holder = view;
    }
    if (right.count > 2 || (!back && !right.count)) return nil;
    [right sortUsingComparator:^NSComparisonResult(SGRMirrorButton *a, SGRMirrorButton *b) {
        return [@(CGRectGetMidX(b.frame)) compare:@(CGRectGetMidX(a.frame))];
    }];
    BOOL grouped = right.count == 2 && right[0].sharedGlass && right[1].sharedGlass && holder;
    for (SGRMirrorButton *button in right) if (button.sharedGlass && !holder) return nil;
    if (right.count == 2 && (right[0].sharedGlass || right[1].sharedGlass) && !grouped) return nil;
    NSMutableArray *buttons = [NSMutableArray arrayWithObjects:back ?: (id)NSNull.null,
        right.count ? right[0] : (id)NSNull.null, right.count > 1 ? right[1] : (id)NSNull.null, nil];
    NSMutableArray *originals = [NSMutableArray array];
    NSMutableArray *frames = [NSMutableArray array];
    for (id object in buttons) {
        if (object == NSNull.null) { [frames addObject:[NSValue valueWithCGRect:CGRectZero]]; continue; }
        SGRMirrorButton *button = object;
        if (!SGRPinnedHeaderGlyph(button) || fabs(button.bounds.size.height - SGRGlassCircleSize) > 2) return nil;
        [originals addObject:button];
        [frames addObject:[NSValue valueWithCGRect:hostedFrame(button, host)]];
    }
    if (holder && right.firstObject.sharedGlass) [originals addObject:holder];
    SGRHeaderHostState *state = [SGRHeaderHostState new];
    state.buttons = buttons;
    state.originals = originals;
    state.frames = frames;
    state.grouped = grouped;
    state.page = page;
    state.playlistGroup = holder && right.count && right.firstObject.sharedGlass;
    return state;
}

static BOOL menuUsesView(UIView *view, NSUInteger depth) {
    if (SGRGlassGroupMenuOpen(view) || SGRDropdownIsPresentingFrom(view)) return YES;
    if (depth < 2) for (UIView *sub in view.subviews) if (menuUsesView(sub, depth + 1)) return YES;
    return NO;
}

@interface SGRHeaderMorphCoordinator : NSObject
@property(nonatomic, weak) UINavigationController *navigation;
@property(nonatomic, strong) NSHashTable<UIView *> *pages;
@property(nonatomic, strong) SGRHeaderHostView *host;
@property(nonatomic, strong) NSArray<SGRHeaderHostSlot *> *slots;
@property(nonatomic, strong) NSArray<UIView *> *panes;
@property(nonatomic, strong) NSArray<UIView *> *suppressed;
@property(nonatomic, strong) NSMapTable<UIView *, NSNumber *> *accessibility;
@property(nonatomic, weak) id<UIViewControllerTransitionCoordinator> handled;
@property(nonatomic, weak) SGRMirrorButton *menuSource;
@property(nonatomic) CFTimeInterval menuUntil;
@property(nonatomic) BOOL running, scheduled, menuCheckScheduled;
@property(nonatomic, weak) UIView *lastPage;
@property(nonatomic) BOOL lastPlaylistGroup, lastGrouped;
- (void)refresh;
- (void)schedule;
@end
@implementation SGRHeaderMorphCoordinator
- (instancetype)init {
    if (!(self = [super init])) return nil;
    _pages = [NSHashTable weakObjectsHashTable];
    _accessibility = [NSMapTable weakToStrongObjectsMapTable];
    return self;
}
- (void)restoreOriginalsExcept:(NSArray<UIView *> *)keep {
    for (UIView *view in self.suppressed) {
        if ([keep containsObject:view]) continue;
        [view.layer removeAnimationForKey:kHeaderMorphOpacity];
        NSNumber *prior = [self.accessibility objectForKey:view];
        if (prior) view.isAccessibilityElement = prior.boolValue && view.userInteractionEnabled;
        [self.accessibility removeObjectForKey:view];
    }
    self.suppressed = keep;
}
- (void)suppress:(NSArray<UIView *> *)views {
    [self restoreOriginalsExcept:views];
    for (UIView *view in views) {
        if (![self.accessibility objectForKey:view]) [self.accessibility setObject:@(view.isAccessibilityElement) forKey:view];
        view.isAccessibilityElement = NO;
        if ([view.layer animationForKey:kHeaderMorphOpacity]) continue;
        CABasicAnimation *hide = [CABasicAnimation animationWithKeyPath:@"opacity"];
        hide.fromValue = @0; hide.toValue = @0; hide.duration = 1;
        hide.repeatCount = HUGE_VALF;
        [view.layer addAnimation:hide forKey:kHeaderMorphOpacity];
    }
}
- (void)clear {
    [self restoreOriginalsExcept:@[]];
    self.host.hidden = YES;
    self.lastPage = nil; self.lastPlaylistGroup = NO; self.lastGrouped = NO;
    for (SGRHeaderHostSlot *slot in self.slots) { slot.original = nil; slot.enabled = NO; slot.isAccessibilityElement = NO; }
}
- (void)ensureHost:(UIView *)root {
    if (!self.host) {
        self.host = [SGRHeaderHostView new];
        self.host.accessibilityIdentifier = @"Vitrine.SharedNavigationHeader";
        self.host.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        self.host.backgroundColor = UIColor.clearColor;
        NSMutableArray *panes = [NSMutableArray array], *slots = [NSMutableArray array];
        for (NSUInteger i = 0; i < 3; i++) {
            UIView *pane = [UIView new]; pane.userInteractionEnabled = NO; pane.accessibilityElementsHidden = YES;
            [self.host addSubview:pane]; [panes addObject:pane];
        }
        for (NSUInteger i = 0; i < 3; i++) {
            SGRHeaderHostSlot *slot = [SGRHeaderHostSlot new];
            [slot addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
            [self.host addSubview:slot]; [slots addObject:slot];
        }
        self.panes = panes; self.slots = slots;
    }
    if (self.host.superview != root) [root addSubview:self.host];
    else if (root.subviews.lastObject != self.host) [root bringSubviewToFront:self.host];
    if (!CGRectEqualToRect(self.host.frame, root.bounds)) self.host.frame = root.bounds;
}
- (void)checkMenuLater {
    if (self.menuCheckScheduled) return;
    self.menuCheckScheduled = YES;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        typeof(self) self = weakSelf;
        self.menuCheckScheduled = NO;
        [self refresh];
    });
}
- (void)tapped:(SGRHeaderHostSlot *)slot {
    SGRMirrorButton *source = slot.original;
    if (!source.window || self.running || !source.userInteractionEnabled || source.hidden) return;
    // Keep existing menu anchors and group morphs intact. The persistent slots
    // resume when the menu closes; Back stays hosted during navigation.
    if (slot != self.slots.firstObject) {
        self.menuSource = source;
        self.menuUntil = CACurrentMediaTime() + 0.8;
        [self clear];
        [self checkMenuLater];
    }
    if ([source.accessibilityIdentifier isEqualToString:@"Vitrine.PlaylistSort"])
        SGRNotePlaylistSortSource(source);
    [source sendActionsForControlEvents:UIControlEventTouchDown];
    [source sendActionsForControlEvents:UIControlEventTouchUpInside];
}
- (SGRHeaderHostState *)stateFor:(UIViewController *)controller root:(UIView *)root {
    UIView *view = controller.viewIfLoaded;
    if (!view) return nil;
    // Hosted Spotify pages register their own root, which may be a child of
    // the navigation controller's top page template.
    SGRHeaderHostState *best = nil;
    CGFloat bestArea = 0;
    for (UIView *page in self.pages.allObjects) {
        if (page != view && ![page isDescendantOfView:view]) continue;
        CGFloat area = page.bounds.size.width * page.bounds.size.height;
        if (area < bestArea) continue;
        SGRHeaderHostState *candidate = headerHostState(page, root);
        if (candidate) { best = candidate; bestArea = area; }
    }
    return best ?: headerHostState(view, root);
}
- (void)applyState:(SGRHeaderHostState *)state animated:(BOOL)animated {
    if (!state) { [self clear]; return; }
    BOOL sortMorph = animated && !self.running && !self.host.hidden && !SGRReduceMotion() &&
        self.lastPage == state.page && self.lastPlaylistGroup && state.playlistGroup && self.lastGrouped != state.grouped;
    UIView *rightPane = self.panes[1];
    SGRHeaderHostSlot *sortSlot = self.slots[2];
    CGPoint oldSortCentre = sortSlot.center;
    CGFloat oldSortAlpha = sortSlot.alpha;
    if (sortMorph) SGRGlassNoteLeaving(rightPane);
    self.lastPage = state.page;
    self.lastPlaylistGroup = state.playlistGroup;
    self.lastGrouped = state.grouped;
    self.host.hidden = NO;
    struct { CGRect frames[3], paneFrames[3]; CGFloat alphas[3], paneAlphas[3]; } target = {0};
    BOOL changed = NO;
    for (NSUInteger i = 0; i < 3; i++) {
        SGRHeaderHostSlot *slot = self.slots[i];
        id candidate = state.buttons[i];
        SGRMirrorButton *source = candidate == NSNull.null ? nil : candidate;
        target.frames[i] = source ? state.frames[i].CGRectValue : slot.frame;
        if (!source && i == 2 && state.grouped == NO && state.buttons[1] != (id)NSNull.null) target.frames[i] = state.frames[1].CGRectValue;
        target.alphas[i] = source ? source.alpha : 0;
        if (!CGRectEqualToRect(slot.frame, target.frames[i]) || fabs(slot.alpha - target.alphas[i]) > 0.001) changed = YES;
        if (source) {
            UIImageView *glyph = SGRPinnedHeaderGlyph(source);
            BOOL glyphChanged = ![slot.glyph.image isEqual:glyph.image] || ![slot.glyph.tintColor isEqual:glyph.tintColor];
            if (glyphChanged && slot.original && (animated || self.running) && !SGRReduceMotion()) {
                slot.previousGlyph.image = slot.glyph.image;
                slot.previousGlyph.tintColor = slot.glyph.tintColor;
                slot.previousGlyph.frame = slot.glyph.frame;
                slot.previousGlyph.alpha = 1;
                slot.glyph.alpha = 0;
                changed = YES;
            }
            slot.glyph.image = glyph.image;
            slot.glyph.tintColor = glyph.tintColor;
            slot.glyph.frame = glyph.frame;
            slot.accessibilityLabel = source.accessibilityLabel;
            slot.accessibilityIdentifier = source.accessibilityIdentifier;
            slot.accessibilityTraits = source.accessibilityTraits;
        }
        slot.original = source;
        slot.enabled = source && source.userInteractionEnabled && !self.running;
        slot.isAccessibilityElement = slot.enabled;
    }
    target.paneFrames[0] = target.frames[0];
    target.paneFrames[1] = state.grouped ? CGRectUnion(target.frames[1], target.frames[2]) : target.frames[1];
    target.paneFrames[2] = target.frames[2];
    target.paneAlphas[0] = target.alphas[0];
    target.paneAlphas[1] = target.alphas[1];
    target.paneAlphas[2] = state.grouped ? 0 : target.alphas[2];
    for (NSUInteger i = 0; i < 3; i++)
        if (!CGRectEqualToRect(self.panes[i].frame, target.paneFrames[i]) || fabs(self.panes[i].alpha - target.paneAlphas[i]) > 0.001) changed = YES;
    // Keep one persistent outer pane through 88 -> 44; its glass follows
    // the animated bounds. Missing inner buttons collapse into the right slot.
    void (^layout)(void) = ^{
        for (NSUInteger i = 0; i < 3; i++) {
            SGRHeaderHostSlot *slot = self.slots[i]; UIView *pane = self.panes[i];
            if (!CGRectEqualToRect(slot.frame, target.frames[i])) slot.frame = target.frames[i];
            slot.alpha = target.alphas[i];
            slot.glyph.alpha = 1;
            slot.previousGlyph.alpha = 0;
            if (!CGRectEqualToRect(pane.frame, target.paneFrames[i])) pane.frame = target.paneFrames[i];
            pane.alpha = target.paneAlphas[i];
            if (pane.bounds.size.width > 1) {
                UIView *glass = SGRGlassFillBox(pane, &kHostGlassKey, NO);
                SGRDarkenGlass(glass, &kHostDimKey, SGRGlassCircleSize / 2, SGRBarDim);
            }
        }
    };
    if (sortMorph) {
        // Use the same glass shape/arrival spring as the original page-owned
        // Sort + More group. Keep the actual persistent controls in the host.
        [UIView performWithoutAnimation:layout];
        CASpringAnimation *slide = [CASpringAnimation animationWithKeyPath:@"position.x"];
        slide.additive = YES;
        slide.fromValue = @(oldSortCentre.x - sortSlot.center.x);
        slide.toValue = @0;
        slide.stiffness = 320; slide.damping = 26;
        slide.duration = slide.settlingDuration;
        [sortSlot.layer addAnimation:slide forKey:@"sgr.playlist.sort.slide"];
        CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
        fade.fromValue = @(oldSortAlpha); fade.toValue = @(sortSlot.alpha);
        fade.duration = 0.22;
        fade.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
        [sortSlot.layer addAnimation:fade forKey:@"sgr.playlist.sort.fade"];
        SGRGlassMorphFromLeaving(rightPane, ^UIView *(UIView *host) {
            UIView *glass = SGGlassFor(host, &kHostSortMorphGlassKey);
            glass.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
            return glass;
        });
    } else if (animated && changed && !SGRReduceMotion()) [UIView animateWithDuration:0.38 delay:0 usingSpringWithDamping:0.82 initialSpringVelocity:0
        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:layout completion:nil];
    else if (!animated || changed) layout();
}
- (void)refresh {
    UINavigationController *navigation = self.navigation;
    UIView *root = navigation.viewIfLoaded;
    if (!headerHostOn() || !root.window) { [self clear]; return; }
    if (self.menuSource && (CACurrentMediaTime() < self.menuUntil || menuUsesView(self.menuSource, 0) || navigation.presentedViewController)) {
        [self clear]; [self checkMenuLater]; return;
    }
    self.menuSource = nil;
    if (self.running) return;
    id<UIViewControllerTransitionCoordinator> transition = navigation.transitionCoordinator;
    if (transition && transition.isAnimated && self.handled != transition) {
        UIViewController *from = [transition viewControllerForKey:UITransitionContextFromViewControllerKey];
        UIViewController *to = [transition viewControllerForKey:UITransitionContextToViewControllerKey];
        if (from && to && from != to && (to.navigationController == navigation || from.navigationController == navigation)) {
            SGRHeaderHostState *a = [self stateFor:from root:root], *b = [self stateFor:to root:root];
            if (!a || !b) {
                // The destination may not have laid out yet. Do not cover an
                // unknown page or leave stale controls during the transition.
                [self clear]; self.handled = transition; self.running = YES;
                BOOL registered = [transition animateAlongsideTransition:nil completion:^(__unused id<UIViewControllerTransitionCoordinatorContext> context) {
                    self.running = NO; [self schedule];
                }];
                if (!registered) { self.running = NO; [self schedule]; }
                return;
            }
            [self ensureHost:root]; self.handled = transition; self.running = YES;
            [self applyState:a animated:NO];
            [self suppress:[a.originals arrayByAddingObjectsFromArray:b.originals]];
            self.host.userInteractionEnabled = NO;
            BOOL registered = [transition animateAlongsideTransition:^(__unused id<UIViewControllerTransitionCoordinatorContext> context) {
                [self applyState:b animated:NO];
            } completion:^(id<UIViewControllerTransitionCoordinatorContext> context) {
                self.running = NO; self.host.userInteractionEnabled = YES;
                SGRHeaderHostState *end = context.isCancelled ? a : b;
                [self applyState:end animated:NO]; [self suppress:end.originals]; [self schedule];
            }];
            if (registered) return;
            self.running = NO; self.host.userInteractionEnabled = YES;
        }
    }
    SGRHeaderHostState *state = [self stateFor:navigation.topViewController root:root];
    if (!state) { [self clear]; return; }
    BOOL animate = self.host && !self.host.hidden;
    [self ensureHost:root];
    [self suppress:state.originals];
    [self applyState:state animated:animate];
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
- (void)dealloc { [self restoreOriginalsExcept:@[]]; }
@end

static SGRHeaderMorphCoordinator *headerCoordinator(UINavigationController *navigation) {
    if (!navigation) return nil;
    SGRHeaderMorphCoordinator *coordinator = objc_getAssociatedObject(navigation, &kHeaderMorphKey);
    if (!coordinator && headerHostOn()) {
        coordinator = [SGRHeaderMorphCoordinator new]; coordinator.navigation = navigation;
        objc_setAssociatedObject(navigation, &kHeaderMorphKey, coordinator, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return coordinator;
}
BOOL SGRHeaderHostOwnsPage(UIView *page) {
    if (!page || !headerHostOn()) return NO;
    UINavigationController *navigation = SGRNavigationOf(page);
    if (!navigation) return NO;
    SGRHeaderMorphCoordinator *coordinator = objc_getAssociatedObject(navigation, &kHeaderMorphKey);
    if (!coordinator.host || coordinator.host.hidden) return NO;
    for (UIView *view in coordinator.suppressed) if (view.superview == page) return YES;
    return NO;
}
void SGRHeaderHostRefreshForPage(UIView *page) {
    if (!page || !headerHostOn()) return;
    SGRHeaderMorphCoordinator *coordinator = headerCoordinator(SGRNavigationOf(page));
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
