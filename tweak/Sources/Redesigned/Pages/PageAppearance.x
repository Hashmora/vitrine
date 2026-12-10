// Redesign: the blur Spotify draws behind the bar of its navigation stacks is kept off where a page asks
// (SGRSyncBarBlur). A dressed page took it off only from its own first layout pass, which a page whose bar had not
// been built yet missed, so a tinted header showed for a moment on Recents, Listening stats, Your Premium and the rest, and came back when the app was left and entered again.
// It is now settled as a page is pushed or popped, on every pass of the stack and as the app comes to the front.
// Threading: main thread only.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Pages.h"

// A navigation stack owns the visible toolbar. The page supplies its actions
// and keeps the original anchors for menus.
#import "Redesigned/ContextMenu/SGRDropdownController.h"
#import "SGRHeaderMotion.h"
#import "Redesigned/ContextMenu/ContextMenu.h"
static char kHeaderMorphKey, kHostGlassKey, kHostDimKey, kHostSortMorphGlassKey, kHeaderControlsKey, kHeaderAvatarKey, kLocalHeaderKey;
enum { kHeaderSlotCount = 5 };

@interface SGRHeaderControls : NSObject
@property(nonatomic, weak) UIView *back;
@property(nonatomic, strong) NSPointerArray *trailing;
@property(nonatomic, weak) UIView *group;
@end
@implementation SGRHeaderControls
@end

@interface SGRHeaderHostState : NSObject
@property(nonatomic, copy) NSArray *buttons; // Back, then trailing actions from the outside in.
@property(nonatomic, copy) NSArray<UIView *> *originals;
@property(nonatomic, copy) NSArray<NSValue *> *frames;
@property(nonatomic, copy) NSIndexSet *primaryGroup;
@property(nonatomic) CGRect groupFrame;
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
@property(nonatomic, weak) UIView *original;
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
static UIImageView *headerGlyph(UIView *source) {
    if ([source isKindOfClass:SGRMirrorButton.class]) return SGRPinnedHeaderGlyph((SGRMirrorButton *)source);
    if ([source isKindOfClass:UIButton.class] && ((UIButton *)source).imageView.image) return ((UIButton *)source).imageView;
    return (UIImageView *)SGFirstView(source, ^BOOL(UIView *view) {
        return [view isKindOfClass:UIImageView.class] && ((UIImageView *)view).image && !view.hidden
            && view.alpha > 0.01 && CGRectGetWidth(view.bounds) > 1;
    });
}

static CGRect hostedFrame(UIView *source, UIView *page, UIView *host, BOOL liveY) {
    // The page can be halfway through a horizontal push. The toolbar's
    // model positions stay in the navigation controller's coordinates.
    // Use the full-width page coordinate system, not an inset header row.
    UIView *viewport = page;
    while (viewport.superview && viewport.superview != host &&
           viewport.bounds.size.width < host.bounds.size.width - 2) viewport = viewport.superview;
    CGRect local = SGFrameIn(source, viewport);
    local.origin.y = liveY ? CGRectGetMinY(SGFrameIn(source, host)) :
        [host convertPoint:CGPointMake(0, host.window.safeAreaInsets.top) fromView:host.window].y;
    return local;
}

static SGRHeaderHostState *headerHostState(UIView *page, UIView *host) {
    if (!page.window || page.window != host.window || page.hidden || page.alpha < 0.01 ||
        page.bounds.size.width < host.bounds.size.width * 0.5) return nil;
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
            if (!view.hidden && [view.accessibilityIdentifier isEqualToString:@"Vitrine.PlaylistTrailingGroup"]) holder = view;
        }
    }
    if (right.count >= kHeaderSlotCount || (!back && !right.count)) return nil;
    [right sortUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
        return [@(CGRectGetMidX(SGFrameIn(b, page))) compare:@(CGRectGetMidX(SGFrameIn(a, page)))];
    }];

    NSMutableArray *buttons = [NSMutableArray arrayWithObject:back ?: (id)NSNull.null];
    [buttons addObjectsFromArray:right];
    while (buttons.count < kHeaderSlotCount) [buttons addObject:NSNull.null];

    NSMutableArray<UIView *> *originals = [NSMutableArray array];
    NSMutableArray<NSValue *> *frames = [NSMutableArray array];
    NSMutableIndexSet *group = [NSMutableIndexSet indexSet];
    CGRect groupFrame = holder ? hostedFrame(holder, page, host, YES) : CGRectNull;
    for (NSUInteger i = 0; i < buttons.count; i++) {
        id source = buttons[i];
        if (source == NSNull.null) { [frames addObject:[NSValue valueWithCGRect:CGRectZero]]; continue; }
        UIView *button = source;
        // Some Encore controls draw their symbol in a custom layer; snapshot
        // that control at rest rather than rejecting the entire folder/header.
        CGRect frame = hostedFrame(button, page, host, controls != nil);
        if (CGRectIsEmpty(frame)) return nil;
        [originals addObject:button];
        [frames addObject:[NSValue valueWithCGRect:frame]];
        if (i && holder && CGRectGetMidX(frame) >= CGRectGetMinX(groupFrame) &&
            CGRectGetMidX(frame) <= CGRectGetMaxX(groupFrame)) [group addIndex:i];
    }
    if (group.count) [originals addObject:holder];
    else if (right.count) {
        [group addIndex:1];
        groupFrame = frames[1].CGRectValue;
    }

    SGRHeaderHostState *state = [SGRHeaderHostState new];
    state.buttons = buttons;
    state.originals = originals;
    state.frames = frames;
    state.primaryGroup = group;
    state.groupFrame = group.count ? groupFrame : CGRectZero;
    state.playlistGroup = !controls && holder && [originals containsObject:holder];
    state.page = page;
    return state;
}

static BOOL menuUsesView(UIView *view, NSUInteger depth) {
    if (SGRGlassGroupMenuOpen(view) || SGRDropdownIsPresentingFrom(view)) return YES;
    if (depth < 2) for (UIView *sub in view.subviews) if (menuUsesView(sub, depth + 1)) return YES;
    return NO;
}

@interface SGRHeaderSuppression : NSObject
@property(nonatomic) BOOL accessibilityElement, accessibilityElementsHidden;
@property(nonatomic, strong) CALayer *originalMask;
@property(nonatomic, strong) CALayer *emptyMask;
@end
@implementation SGRHeaderSuppression
@end

@interface SGRHeaderAvatar : NSObject
@property(nonatomic, strong) UIImage *image;
@property(nonatomic, strong) NSData *pixels;
@property(nonatomic) CFTimeInterval capturedAt;
@property(nonatomic) CGSize size;
@end
@implementation SGRHeaderAvatar
@end

// The temporary broad lens uses a compositor mask; live controls keep their
// destination geometry and the outgoing glyphs are never interactive.
@interface SGRHeaderNavigationMotion : NSObject
@property(nonatomic, strong) SGRHeaderHostState *destination;
@property(nonatomic, strong) UIView *outgoing, *lens;
@end
@implementation SGRHeaderNavigationMotion
@end

static void headerGlyphBlur(UIImageView *view, CGFloat radius) {
    if (!view) return;
    @try {
        if (radius < 0.1 || SGRReduceTransparency()) { view.layer.filters = nil; return; }
        id filter = SGFilterOfType(@"gaussianBlur");
        if (filter) {
            [filter setValue:@(radius) forKey:@"inputRadius"];
            view.layer.filters = @[filter];
        }
    } @catch (__unused NSException *exception) {}
}

@interface SGRHeaderMorphCoordinator : NSObject
@property(nonatomic, weak) UINavigationController *navigation;
@property(nonatomic, weak) UIView *localRoot;
@property(nonatomic, strong) UIView *trailingClip, *trailingContent;
@property(nonatomic, strong) NSHashTable<UIView *> *pages;
@property(nonatomic, strong) SGRHeaderHostView *host;
@property(nonatomic, strong) NSArray<SGRHeaderHostSlot *> *slots;
@property(nonatomic, strong) NSArray<UIView *> *panes;
@property(nonatomic, strong) UIView *trailingPane;
@property(nonatomic, strong) NSArray<UIView *> *suppressed;
@property(nonatomic, strong) NSMapTable<UIView *, SGRHeaderSuppression *> *originalAppearance;
@property(nonatomic, weak) id<UIViewControllerTransitionCoordinator> handled;
@property(nonatomic, weak) UIView *menuSource;
@property(nonatomic) CFTimeInterval menuUntil;
@property(nonatomic) BOOL running, scheduled, menuCheckScheduled;
@property(nonatomic, weak) UIView *lastPage;
@property(nonatomic, weak) UIViewController *transitionTarget;
@property(nonatomic, copy) NSArray<UIView *> *transitionOriginals;
@property(nonatomic, weak) UIViewController *pushedPage;
@property(nonatomic, strong) SGRHeaderHostState *pushSource;
@property(nonatomic) BOOL lastPlaylistGroup, lastGrouped;
@property(nonatomic, strong) SGRHeaderNavigationMotion *motion;

- (void)beginNavigationMorphTo:(SGRHeaderHostState *)state;
- (void)beginNavigationMorphTo:(SGRHeaderHostState *)state outgoing:(UIView *)outgoing;
- (UIView *)outgoingToolbar;
- (void)captureTransfer;
- (UIView *)takeTransfer;
- (void)stopNavigationMorph;
- (void)applyState:(SGRHeaderHostState *)state animated:(BOOL)animated;
- (void)refresh;
- (void)schedule;
- (void)preparePushTo:(UIViewController *)destination;
- (void)clear;
@end
// Short-lived visual handoff between separate navigation stacks and modal
// player rows. It never retains source actions or the former controller.
@interface SGRHeaderTransfer : NSObject
@property(nonatomic, weak) SGRHeaderMorphCoordinator *owner;
@property(nonatomic, weak) UIWindow *window;
@property(nonatomic, strong) UIView *toolbar;
@property(nonatomic) CGRect windowFrame;
@property(nonatomic) CFTimeInterval time;
@end
@implementation SGRHeaderTransfer
@end
static SGRHeaderTransfer *sg_headerTransfer;
static __weak SGRHeaderMorphCoordinator *sg_lastNavigationHeader;

@implementation SGRHeaderMorphCoordinator
- (instancetype)init {
    if (!(self = [super init])) return nil;
    _pages = [NSHashTable weakObjectsHashTable];
    _originalAppearance = [NSMapTable weakToStrongObjectsMapTable];
    return self;
}
- (void)restoreOriginalsExcept:(NSArray<UIView *> *)keep {
    for (UIView *view in self.suppressed) {
        if ([keep containsObject:view]) continue;
        SGRHeaderSuppression *prior = [self.originalAppearance objectForKey:view];
        if (!prior) continue;
        view.isAccessibilityElement = prior.accessibilityElement && view.userInteractionEnabled;
        view.accessibilityElementsHidden = prior.accessibilityElementsHidden;
        if (view.layer.mask == prior.emptyMask) view.layer.mask = prior.originalMask;
        [self.originalAppearance removeObjectForKey:view];
    }
    self.suppressed = keep;
}
- (void)suppress:(NSArray<UIView *> *)views {
    [self restoreOriginalsExcept:views];
    for (UIView *view in views) {
        SGRHeaderSuppression *prior = [self.originalAppearance objectForKey:view];
        if (!prior) {
            prior = [SGRHeaderSuppression new];
            prior.accessibilityElement = view.isAccessibilityElement;
            prior.accessibilityElementsHidden = view.accessibilityElementsHidden;
            prior.emptyMask = [CALayer layer];
            [self.originalAppearance setObject:prior forKey:view];
        }
        view.isAccessibilityElement = NO;
        view.accessibilityElementsHidden = YES;
        // A mask hides the original in UIKit's snapshots without changing
        // the visibility or layout state of an arranged control.
        if (view.layer.mask != prior.emptyMask) {
            prior.originalMask = view.layer.mask;
            view.layer.mask = prior.emptyMask;
        }
    }
}
- (void)suppressDestination:(NSArray<UIView *> *)views {
    if (self.running) {
        NSMutableOrderedSet<UIView *> *all = [NSMutableOrderedSet orderedSetWithArray:self.transitionOriginals ?: @[]];
        [all addObjectsFromArray:views ?: @[]];
        self.transitionOriginals = all.array;
        [self suppress:self.transitionOriginals];
    } else [self suppress:views ?: @[]];
}
- (void)clear {
    [self stopNavigationMorph];
    [self restoreOriginalsExcept:self.running ? (self.transitionOriginals ?: @[]) : @[]];
    self.host.hidden = YES;
    self.host.alpha = 1;
    self.host.userInteractionEnabled = YES;
    self.pushedPage = nil;
    self.pushSource = nil;
    self.lastPage = nil; self.lastPlaylistGroup = NO; self.lastGrouped = NO;
    for (SGRHeaderHostSlot *slot in self.slots) { slot.original = nil; slot.enabled = NO; slot.isAccessibilityElement = NO; }
}
- (void)ensureHost:(UIView *)root {
    if (!self.host) {
        self.host = [SGRHeaderHostView new];
        self.host.accessibilityIdentifier = @"Vitrine.SharedNavigationHeader";
        self.host.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        self.host.backgroundColor = UIColor.clearColor;
        self.host.hidden = YES;
        // A pass-through container prevents the full-size overlay from swallowing page touches.
        self.trailingClip = [SGRHeaderHostView new];
        self.trailingContent = [SGRHeaderHostView new];
        [self.host addSubview:self.trailingClip];
        [self.trailingClip addSubview:self.trailingContent];
        NSMutableArray *panes = [NSMutableArray array], *slots = [NSMutableArray array];
        for (NSUInteger i = 0; i < kHeaderSlotCount; i++) {
            UIView *pane = [UIView new]; pane.userInteractionEnabled = NO; pane.accessibilityElementsHidden = YES;
            [(i ? self.trailingContent : self.host) addSubview:pane]; [panes addObject:pane];
        }
        self.trailingPane = [UIView new];
        self.trailingPane.accessibilityIdentifier = @"Vitrine.SharedNavigationTrailingGlass";
        self.trailingPane.userInteractionEnabled = NO;
        self.trailingPane.accessibilityElementsHidden = YES;
        [self.trailingContent addSubview:self.trailingPane];
        for (NSUInteger i = 0; i < kHeaderSlotCount; i++) {
            SGRHeaderHostSlot *slot = [SGRHeaderHostSlot new];
            [slot addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
            [(i ? self.trailingContent : self.host) addSubview:slot]; [slots addObject:slot];
        }
        self.panes = panes; self.slots = slots;
    }
    // Keep the toolbar above the stack's transition view.
    UIView *container = self.localRoot ? nil : root.superview;
    if (container) {
        NSUInteger index = [container.subviews indexOfObjectIdenticalTo:root];
        if (index + 1 >= container.subviews.count || container.subviews[index+1] != self.host)
            [container insertSubview:self.host aboveSubview:root];
    } else if (self.host.superview != root) {
        [root addSubview:self.host];
    }
    CGRect frame = container ? [root convertRect:root.bounds toView:container] : root.bounds;
    if (!CGRectEqualToRect(self.host.frame, frame)) self.host.frame = frame;
    if (!CGRectEqualToRect(self.trailingClip.frame, self.host.bounds)) self.trailingClip.frame = self.host.bounds;
    if (!self.motion && !CGRectEqualToRect(self.trailingContent.frame, self.host.bounds)) self.trailingContent.frame = self.host.bounds;
    if (self.localRoot && self.host.superview == root && root.subviews.lastObject != self.host)
        [root bringSubviewToFront:self.host];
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
    UIView *source = slot.original;
    if (!source.window || self.running || self.motion || !source.userInteractionEnabled || source.hidden) return;
    BOOL pinned = [source isKindOfClass:SGRMirrorButton.class];
    NSString *identifier = source.accessibilityIdentifier;
    UIButton *button = [source isKindOfClass:UIButton.class] ? (UIButton *)source : nil;
    BOOL primaryMenu = button.menu && button.showsMenuAsPrimaryAction;
    UIControl *menuFront = SGRSystemMenuFront(source);
    BOOL usesMenu = primaryMenu || menuFront || (pinned && slot != self.slots.firstObject) ||
        [identifier isEqualToString:@"YourLibraryHeader.plus"] ||
        [identifier isEqualToString:@"YourLibraryFolderHeader.plus"] ||
        [identifier isEqualToString:@"YourLibraryFolderHeader.contextMenu"];
    if (usesMenu) {
        // The toolbar yields its drawing to the original anchor while the
        // existing menu owns it, then reuses the same slots on return.
        self.menuSource = source;
        self.menuUntil = CACurrentMediaTime() + 0.8;
        [self clear];
        [self checkMenuLater];
    }
    if (primaryMenu && SGRDropdownPresent(source, button.menu, nil)) return;
    if (menuFront) {
        [menuFront sendActionsForControlEvents:UIControlEventTouchDown];
        if (SGRFire(menuFront)) return;
    }
    if (pinned) {
        [(UIControl *)source sendActionsForControlEvents:UIControlEventTouchDown];
        [(UIControl *)source sendActionsForControlEvents:UIControlEventTouchUpInside];
        return;
    }
    if (usesMenu) {
        CGPoint middle = CGPointMake(CGRectGetMidX(source.bounds), CGRectGetMidY(source.bounds));
        for (UIView *hit = [source hitTest:middle withEvent:nil]; hit && hit != source; hit = hit.superview) {
            if (![hit isKindOfClass:UIControl.class]) continue;
            [(UIControl *)hit sendActionsForControlEvents:UIControlEventTouchDown];
            if (SGRFire((UIControl *)hit)) return;
        }
    }
    SGRActivate(source);
}
- (SGRHeaderHostState *)stateFor:(UIViewController *)controller root:(UIView *)root {
    UIView *view = controller.viewIfLoaded;
    if (!view) return nil;
    // Hosted Spotify pages register their own root, which may be a child of
    // the navigation controller's top page template.
    SGRHeaderHostState *best = nil;
    CGFloat bestArea = 0;
    BOOL bestExplicit = NO;
    for (UIView *page in self.pages.allObjects) {
        if (page != view && ![page isDescendantOfView:view]) continue;
        if (headerVisibleAlpha(page, view) < 0.01) continue;
        CGFloat area = page.bounds.size.width * page.bounds.size.height;
        BOOL explicit = objc_getAssociatedObject(page, &kHeaderControlsKey) != nil;
        if (best && ((bestExplicit && !explicit) || (bestExplicit == explicit && area < bestArea))) continue;
        if (best && bestExplicit == explicit && area == bestArea && !headerPageAbove(page, best.page, view)) continue;
        SGRHeaderHostState *candidate = headerHostState(page, root);
        if (candidate) { best = candidate; bestArea = area; bestExplicit = explicit; }
    }
    return best ?: headerHostState(view, root);
}
- (UIImage *)imageForAvatar:(UIView *)source {
    // The avatar can be an image or Spotify's initials and background views.
    // Render its own contents with the toolbar's temporary mask removed.
    SGRHeaderAvatar *cached = objc_getAssociatedObject(source, &kHeaderAvatarKey);
    if (cached.image && CGSizeEqualToSize(cached.size, source.bounds.size) &&
        CACurrentMediaTime() - cached.capturedAt < 0.25) return cached.image;
    SGRHeaderSuppression *prior = [self.originalAppearance objectForKey:source];
    CALayer *layer = source.layer;
    CALayer *mask = layer.mask;
    CGRect bounds = source.bounds;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (mask && mask == prior.emptyMask) layer.mask = prior.originalMask;
    NSMutableArray<UIView *> *hiddenGlass = [NSMutableArray array];
    {
        for (UIView *child in source.subviews) {
            if ([child isKindOfClass:SGLegacyGlassView.class] && !child.hidden) {
                child.hidden = YES; [hiddenGlass addObject:child];
            }
        }
    }
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:bounds.size];
    UIImage *image = [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        CGContextTranslateCTM(context.CGContext, -bounds.origin.x, -bounds.origin.y);
        [layer renderInContext:context.CGContext];
    }];
    for (UIView *child in hiddenGlass) child.hidden = NO;
    if (layer.mask != mask) layer.mask = mask;
    [CATransaction commit];

    // Keep the same UIImage when a layout pass redraws an unchanged avatar.
    CGDataProviderRef provider = image.CGImage ? CGImageGetDataProvider(image.CGImage) : NULL;
    NSData *pixels = provider ? CFBridgingRelease(CGDataProviderCopyData(provider)) : nil;
    if (cached && [pixels isEqual:cached.pixels]) { cached.capturedAt = CACurrentMediaTime(); return cached.image; }
    if (!cached) {
        cached = [SGRHeaderAvatar new];
        objc_setAssociatedObject(source, &kHeaderAvatarKey, cached, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    cached.capturedAt = CACurrentMediaTime(); cached.size = bounds.size;
    cached.pixels = pixels;
    cached.image = image;
    return image;
}
- (void)applyState:(SGRHeaderHostState *)state animated:(BOOL)animated {
    if (!state) { [self clear]; return; }
    BOOL grouped = state.primaryGroup.count > 1;
    BOOL sortMorph = animated && !self.running && !self.host.hidden && !SGRReduceMotion() &&
        self.lastPage == state.page && self.lastPlaylistGroup && state.playlistGroup && self.lastGrouped != grouped;
    UIView *rightPane = self.trailingPane;
    SGRHeaderHostSlot *sortSlot = self.slots[2];
    CGPoint oldSortCentre = sortSlot.center;
    CGFloat oldSortAlpha = sortSlot.alpha;
    if (sortMorph) SGRGlassNoteLeaving(rightPane);
    self.lastPage = state.page;
    self.lastPlaylistGroup = state.playlistGroup;
    self.lastGrouped = grouped;
    self.host.hidden = NO;
    struct { CGRect frames[kHeaderSlotCount]; CGFloat alphas[kHeaderSlotCount], paneAlphas[kHeaderSlotCount]; } target = {0};
    CGRect groupFrame = CGRectIsEmpty(state.groupFrame) ? rightPane.frame : state.groupFrame;
    CGFloat groupAlpha = 0;
    for (NSUInteger index = state.primaryGroup.firstIndex; index != NSNotFound; index = [state.primaryGroup indexGreaterThanIndex:index]) {
        id source = state.buttons[index];
        if (source != NSNull.null) groupAlpha = MAX(groupAlpha, headerVisibleAlpha(source,state.page));
    }
    BOOL changed = !CGRectEqualToRect(rightPane.frame, groupFrame) || fabs(rightPane.alpha - groupAlpha) > 0.001;
    for (NSUInteger i = 0; i < kHeaderSlotCount; i++) {
        SGRHeaderHostSlot *slot = self.slots[i];
        id candidate = state.buttons[i];
        UIView *source = candidate == NSNull.null ? nil : candidate;
        target.frames[i] = source ? state.frames[i].CGRectValue : slot.frame;
        if (!source && i && state.primaryGroup.count) target.frames[i] = state.frames[state.primaryGroup.lastIndex].CGRectValue;
        target.alphas[i] = headerVisibleAlpha(source,state.page);
        target.paneAlphas[i] = [state.primaryGroup containsIndex:i] ? 0 : target.alphas[i];
        if (fabs(self.panes[i].alpha - target.paneAlphas[i]) > 0.001) changed = YES;
        if (!CGRectEqualToRect(slot.frame, target.frames[i]) || fabs(slot.alpha - target.alphas[i]) > 0.001) changed = YES;
        if (source) {
            BOOL avatar = SGRIsAvatar(source);
            UIImageView *glyph = avatar ? nil : headerGlyph(source);
            BOOL rendered = avatar || !glyph.image;
            UIImage *image = rendered ? [self imageForAvatar:source] : glyph.image;
            UIColor *tint = glyph.tintColor;
            CGRect glyphFrame = rendered ? (CGRect){CGPointZero, source.bounds.size} :
                ([source isKindOfClass:SGRMirrorButton.class] ? glyph.frame : SGFrameIn(glyph, source));
            BOOL glyphChanged = ![slot.glyph.image isEqual:image] ||
                (slot.glyph.tintColor != tint && ![slot.glyph.tintColor isEqual:tint] && !avatar);
            if (glyphChanged && slot.original && (animated || self.running) && !SGRReduceMotion()) {
                slot.previousGlyph.image = slot.glyph.image;
                slot.previousGlyph.tintColor = slot.glyph.tintColor;
                slot.previousGlyph.frame = slot.glyph.frame;
                slot.previousGlyph.alpha = 1;
                slot.glyph.alpha = 0;
                changed = YES;
            }
            slot.glyph.image = image;
            slot.glyph.tintColor = tint;
            slot.glyph.frame = glyphFrame;
            slot.accessibilityLabel = source.accessibilityLabel;
            slot.accessibilityIdentifier = source.accessibilityIdentifier;
            slot.accessibilityTraits = source.accessibilityTraits;
        } else {
            [slot.layer removeAllAnimations];
            [self.panes[i].layer removeAllAnimations];
            [slot.glyph.layer removeAllAnimations];
            [slot.previousGlyph.layer removeAllAnimations];
            slot.glyph.image = nil;
            slot.previousGlyph.image = nil;
            slot.accessibilityLabel = nil;
            slot.accessibilityIdentifier = nil;
        }
        slot.original = source;
        slot.enabled = source && source.userInteractionEnabled && !self.running &&
            (![source isKindOfClass:UIControl.class] || ((UIControl *)source).enabled);
        slot.isAccessibilityElement = slot.enabled;
    }
    void (^layout)(void) = ^{
        rightPane.frame = groupFrame;
        rightPane.alpha = groupAlpha;
        for (NSUInteger i = 0; i < kHeaderSlotCount; i++) {
            SGRHeaderHostSlot *slot = self.slots[i];
            UIView *pane = self.panes[i];
            if (!CGRectEqualToRect(slot.frame, target.frames[i])) slot.frame = target.frames[i];
            slot.alpha = target.alphas[i];
            slot.glyph.alpha = 1;
            slot.previousGlyph.alpha = 0;
            if (!CGRectEqualToRect(pane.frame, target.frames[i])) pane.frame = target.frames[i];
            pane.alpha = target.paneAlphas[i];
            if (pane.alpha > 0 && pane.bounds.size.width > 1) {
                UIView *glass = SGRGlassFillBox(pane, &kHostGlassKey, NO);
                SGRDarkenGlass(glass, &kHostDimKey, pane.bounds.size.height / 2, SGRBarDim);
            }
        }
        if (groupAlpha > 0) {
            UIView *glass = SGRGlassFillBox(rightPane, &kHostGlassKey, NO);
            SGRDarkenGlass(glass, &kHostDimKey, groupFrame.size.height / 2, SGRBarDim);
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
- (void)stopNavigationMorph {
    SGRHeaderNavigationMotion *old = self.motion;
    self.motion = nil;
    [self.trailingContent.layer removeAllAnimations];
    self.trailingContent.transform = CGAffineTransformIdentity;
    self.trailingContent.alpha = 1;
    self.trailingClip.layer.mask = nil;
    [old.outgoing removeFromSuperview];
    [old.lens removeFromSuperview];
    for (SGRHeaderHostSlot *slot in self.slots) {
        [slot.layer removeAllAnimations];
        [slot.glyph.layer removeAllAnimations];
        [slot.previousGlyph.layer removeAllAnimations];
        headerGlyphBlur(slot.glyph, 0);
        headerGlyphBlur(slot.previousGlyph, 0);
        slot.glyph.alpha = 1;
        slot.previousGlyph.alpha = 0;
        slot.previousGlyph.image = nil;
    }
}
- (UIView *)outgoingToolbar {
    UIView *outgoing = [[UIView alloc] initWithFrame:self.host.bounds];
    outgoing.accessibilityIdentifier = @"Vitrine.SharedNavigationOutgoing";
    outgoing.userInteractionEnabled = NO;
    outgoing.accessibilityElementsHidden = YES;
    // Draw the old glass at its original size. No screenshot of the whole
    // screen, no resizing a live backdrop, no per-frame layer filter updates.
    NSArray *surfaces = [self.panes arrayByAddingObject:self.trailingPane];
    for (UIView *surface in surfaces) {
        if (surface.alpha < 0.01 || CGRectIsEmpty(surface.frame)) continue;
        UIView *pane = [[UIView alloc] initWithFrame:surface.frame];
        pane.alpha = surface.alpha;
        if (surface == self.panes.firstObject) pane.accessibilityIdentifier = @"Vitrine.HeaderOutgoingBack";
        [outgoing addSubview:pane];
        UIView *glass = SGRGlassFillBox(pane, &kHostGlassKey, NO);
        SGRDarkenGlass(glass, &kHostDimKey, pane.bounds.size.height/2, SGRBarDim);
    }
    for (SGRHeaderHostSlot *slot in self.slots) {
        if (slot.alpha < 0.01 || !slot.glyph.image) continue;
        UIImageView *glyph = [[UIImageView alloc] initWithImage:slot.glyph.image];
        glyph.tintColor = slot.glyph.tintColor;
        glyph.contentMode = slot.glyph.contentMode;
        glyph.frame = CGRectOffset(slot.glyph.frame, CGRectGetMinX(slot.frame), CGRectGetMinY(slot.frame));
        glyph.alpha = slot.alpha;
        if (slot == self.slots.firstObject) glyph.accessibilityIdentifier = @"Vitrine.HeaderOutgoingBack";
        else headerGlyphBlur(glyph, 6);
        [outgoing addSubview:glyph];
    }
    return outgoing;
}
- (void)captureTransfer {
    if (self.host.hidden || !self.host.window || !self.lastPage || SGRReduceMotion()) return;
    SGRHeaderTransfer *transfer = [SGRHeaderTransfer new];
    transfer.owner = self;
    transfer.window = self.host.window;
    transfer.windowFrame = [self.host convertRect:self.host.bounds toView:transfer.window];
    transfer.toolbar = [self outgoingToolbar];
    transfer.time = CACurrentMediaTime();
    sg_headerTransfer = transfer;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45*NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (sg_headerTransfer == transfer) sg_headerTransfer = nil;
    });
}
- (UIView *)takeTransfer {
    SGRHeaderTransfer *transfer = sg_headerTransfer;
    if (!transfer || transfer.owner == self || !transfer.window || transfer.window != self.host.window ||
        CACurrentMediaTime()-transfer.time > 0.45 || SGRReduceMotion()) return nil;
    sg_headerTransfer = nil;
    UIView *toolbar = transfer.toolbar;
    toolbar.frame = [self.host convertRect:transfer.windowFrame fromView:transfer.window];
    return toolbar;
}
- (void)beginNavigationMorphTo:(SGRHeaderHostState *)state {
    [self beginNavigationMorphTo:state outgoing:nil];
}
// Compare identities, not geometry: a layout pass moving an existing control
// must not restart the navigation animation. A removed action is different.
- (BOOL)matchesButtons:(SGRHeaderHostState *)state {
    if (!state || self.lastPage != state.page || self.lastGrouped != (state.primaryGroup.count > 1)) return NO;
    for (NSUInteger i = 0; i < kHeaderSlotCount; ++i) {
        id source = state.buttons[i];
        if (self.slots[i].original != (source == NSNull.null ? nil : source)) return NO;
    }
    return YES;
}
- (void)beginNavigationMorphTo:(SGRHeaderHostState *)state outgoing:(UIView *)outgoing {
    if (!state || (self.host.hidden && !outgoing) || SGRReduceMotion()) { [self applyState:state animated:NO]; return; }
    if (self.motion) [self stopNavigationMorph];
    SGRHeaderNavigationMotion *m = [SGRHeaderNavigationMotion new];
    m.destination = state;
    m.outgoing = outgoing ?: [self outgoingToolbar];
    CGRect old = CGRectNull;
    BOOL oldBack = NO;
    for (UIView *view in m.outgoing.subviews) {
        if ([view.accessibilityIdentifier isEqualToString:@"Vitrine.HeaderOutgoingBack"]) { oldBack = YES; continue; }
        if (![view isKindOfClass:UIImageView.class]) old = CGRectUnion(old, view.frame);
    }
    self.host.hidden = NO;
    [self.host insertSubview:m.outgoing belowSubview:self.trailingClip];
    [UIView performWithoutAnimation:^{ [self applyState:state animated:NO]; }];
    self.motion = m;
    BOOL newBack = self.slots.firstObject.original != nil;
    if (oldBack && newBack) {
        for (UIView *view in m.outgoing.subviews)
            if ([view.accessibilityIdentifier isEqualToString:@"Vitrine.HeaderOutgoingBack"]) view.hidden = YES;
    }
    CGRect target = state.groupFrame;
    // The full-cycle recording shows a travelling rounded edge, a broad
    // blurred intermediate lens, then a smaller overshoot/settling phase.
    // Build that lens once at its maximum size; animate only its mask path.
    if (state.primaryGroup.count && !CGRectIsEmpty(target) && !CGRectIsNull(target)) {
        CGFloat right = CGRectGetMaxX(target), height = CGRectGetHeight(target);
        CGFloat oldWidth = CGRectIsNull(old) ? 0 : CGRectGetWidth(old);
        CGFloat width = CGRectGetWidth(target);
        CGFloat available = MAX(width, right - CGRectGetMinX(self.host.bounds));
        CGFloat peak = SGRHeaderMotionPeak(oldWidth, width, available);
        CGFloat initial = MIN(peak, SGRHeaderMotionStart(oldWidth, width));
        CGFloat tall = height + 5;
        CGRect frame = CGRectMake(right - peak, CGRectGetMidY(target) - tall/2, peak, tall);
        UIView *lens = [[UIView alloc] initWithFrame:frame];
        lens.accessibilityIdentifier = @"Vitrine.SharedNavigationTransitionLens";
        lens.userInteractionEnabled = NO; lens.accessibilityElementsHidden = YES;
        [self.trailingContent insertSubview:lens aboveSubview:self.trailingPane];
        UIView *glass = SGRGlassFillBox(lens, &kHostGlassKey, NO);
        SGRDarkenGlass(glass, &kHostDimKey, tall/2, SGRBarDim);
        m.lens = lens;
        self.trailingPane.alpha = 0;
        UIBezierPath *(^outline)(CGFloat, CGFloat) = ^UIBezierPath *(CGFloat w, CGFloat h) {
            CGRect r = CGRectMake(peak-w, (tall-h)/2, w, h);
            CGFloat radius = MIN(w,h)/2;
            CGFloat l = CGRectGetMinX(r), t = CGRectGetMinY(r), rr = CGRectGetMaxX(r), b = CGRectGetMaxY(r);
            UIBezierPath *path = [UIBezierPath bezierPath];
            // Four identical cubic segments at every size, including a circle.
            CGFloat k = radius * 0.5522847498;
            [path moveToPoint:CGPointMake(l+radius,t)];
            [path addLineToPoint:CGPointMake(rr-radius,t)];
            [path addCurveToPoint:CGPointMake(rr,t+radius) controlPoint1:CGPointMake(rr-radius+k,t) controlPoint2:CGPointMake(rr,t+radius-k)];
            [path addLineToPoint:CGPointMake(rr,b-radius)];
            [path addCurveToPoint:CGPointMake(rr-radius,b) controlPoint1:CGPointMake(rr,b-radius+k) controlPoint2:CGPointMake(rr-radius+k,b)];
            [path addLineToPoint:CGPointMake(l+radius,b)];
            [path addCurveToPoint:CGPointMake(l,b-radius) controlPoint1:CGPointMake(l+radius-k,b) controlPoint2:CGPointMake(l,b-radius+k)];
            [path addLineToPoint:CGPointMake(l,t+radius)];
            [path addCurveToPoint:CGPointMake(l+radius,t) controlPoint1:CGPointMake(l,t+radius-k) controlPoint2:CGPointMake(l+radius-k,t)];
            [path closePath]; return path;
        };
        CAShapeLayer *mask = [CAShapeLayer layer];
        mask.frame = lens.bounds; mask.fillColor = UIColor.blackColor.CGColor;
        mask.path = outline(width,height).CGPath; lens.layer.mask = mask;
        NSArray *paths = @[(__bridge id)outline(initial,height).CGPath,
                           (__bridge id)outline(peak,tall).CGPath,
                           (__bridge id)outline(MAX(1,width*0.97),height).CGPath,
                           (__bridge id)outline(width,height).CGPath];
        CAKeyframeAnimation *shape = [CAKeyframeAnimation animationWithKeyPath:@"path"];
        shape.values = paths; shape.keyTimes = @[@0,@0.34,@0.76,@1];
        shape.timingFunctions = @[[CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut],
                                  [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut],
                                  [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut]];
        shape.duration = SGRHeaderMotionDuration;
        [mask addAnimation:shape forKey:@"sgr.header.fold"];
        // A thin moving edge follows the mask, not the broad backdrop's border.
        CAShapeLayer *edge = [CAShapeLayer layer];
        edge.frame = lens.bounds; edge.path = mask.path; edge.fillColor = UIColor.clearColor.CGColor;
        edge.strokeColor = [UIColor colorWithWhite:1 alpha:0.14].CGColor; edge.lineWidth = 0.5;
        [lens.layer addSublayer:edge]; [edge addAnimation:shape forKey:@"sgr.header.fold"];
    }
    for (SGRHeaderHostSlot *slot in self.slots) {
        slot.enabled = NO; slot.isAccessibilityElement = NO;
        if (slot == self.slots.firstObject && oldBack && newBack) continue;
        if (slot.glyph.image && slot.alpha > 0.01) {
            slot.previousGlyph.image = slot.glyph.image;
            slot.previousGlyph.tintColor = slot.glyph.tintColor;
            slot.previousGlyph.frame = slot.glyph.frame;
            headerGlyphBlur(slot.previousGlyph, 6);
            slot.previousGlyph.alpha = 0;
            slot.glyph.alpha = 0;
        }
    }
    [UIView animateWithDuration:SGRHeaderOutgoingDuration delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
        m.outgoing.alpha = 0;
    } completion:^(__unused BOOL finished) {
        if (self.motion == m) [m.outgoing removeFromSuperview];
    }];
    [UIView animateKeyframesWithDuration:0.30 delay:0 options:UIViewKeyframeAnimationOptionCalculationModeLinear animations:^{
        [UIView addKeyframeWithRelativeStartTime:0 relativeDuration:0.36 animations:^{
            for (SGRHeaderHostSlot *slot in self.slots)
                if (!(slot == self.slots.firstObject && oldBack && newBack) && slot.previousGlyph.image) slot.previousGlyph.alpha = 0.75;
        }];
        [UIView addKeyframeWithRelativeStartTime:0.36 relativeDuration:0.64 animations:^{
            for (SGRHeaderHostSlot *slot in self.slots) { slot.previousGlyph.alpha = 0; slot.glyph.alpha = 1; }
        }];
    } completion:nil];
    // Keep completion independent of the page's spring; no captured state
    // is reapplied after a newer fragment has supplied different buttons.
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(SGRHeaderMotionDuration * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        typeof(self) self = weakSelf;
        if (!self || self.motion != m) return;
        [self stopNavigationMorph];
        UIView *root = self.localRoot ?: self.navigation.viewIfLoaded;
        SGRHeaderHostState *latest = self.localRoot ? headerHostState(root,root) :
            [self stateFor:(self.transitionTarget ?: self.navigation.topViewController) root:root];
        [UIView performWithoutAnimation:^{ [self applyState:latest animated:NO]; }];
        [self suppressDestination:latest.originals];
        [self schedule];
    });
}
- (void)preparePushTo:(UIViewController *)destination {
    UINavigationController *navigation = self.navigation;
    if (!self.host || self.host.hidden || !navigation.viewIfLoaded.window) return;
    self.pushSource = [self stateFor:navigation.topViewController root:navigation.view];
    self.pushedPage = self.pushSource ? destination : nil;
}
- (void)refresh {
    UINavigationController *navigation = self.navigation;
    UIView *root = self.localRoot ?: navigation.viewIfLoaded;
    if (!headerHostOn() || !root.window) { [self clear]; return; }
    if (self.menuSource && (CACurrentMediaTime() < self.menuUntil || menuUsesView(self.menuSource, 0) || navigation.presentedViewController)) {
        [self clear]; [self checkMenuLater]; return;
    }
    self.menuSource = nil;
    if (self.localRoot) {
        SGRHeaderHostState *state = headerHostState(root, root);
        if (!state) { [self clear]; return; }
        if (self.motion && [self matchesButtons:state]) return;
        if (self.motion) {
            [self stopNavigationMorph];
            [self suppressDestination:state.originals];
            [UIView performWithoutAnimation:^{ [self applyState:state animated:NO]; }];
            return;
        }
        self.host.userInteractionEnabled = YES;
        [self ensureHost:root];
        UIView *outgoing = [self takeTransfer];
        if (!outgoing && !self.lastPage && sg_lastNavigationHeader.host.window == self.host.window) {
            [sg_lastNavigationHeader captureTransfer]; outgoing = [self takeTransfer];
        }
        BOOL changed = !self.host.hidden && ![self matchesButtons:state];
        [self suppressDestination:state.originals];
        if (outgoing || changed) [self beginNavigationMorphTo:state outgoing:outgoing];
        else [self applyState:state animated:NO];
        return;
    }
    id<UIViewControllerTransitionCoordinator> transition = navigation.transitionCoordinator;
    if (transition && transition.isAnimated && self.handled != transition) {
        UIViewController *from = [transition viewControllerForKey:UITransitionContextFromViewControllerKey];
        UIViewController *to = [transition viewControllerForKey:UITransitionContextToViewControllerKey];
        if (from && to && from != to && (to.navigationController == navigation || from.navigationController == navigation)) {
            SGRHeaderHostState *a = to == self.pushedPage ? self.pushSource : nil;
            if (!a) a = [self stateFor:from root:root];
            SGRHeaderHostState *b = [self stateFor:to root:root];
            self.pushSource = nil; self.pushedPage = nil;
            [self stopNavigationMorph];
            [self ensureHost:root]; self.handled = transition;
            self.running = YES; self.transitionTarget = to;
            self.host.userInteractionEnabled = NO;
            UIView *outgoing = (!self.host.hidden && a) ? [self outgoingToolbar] : nil;
            // No target toolbar is a legitimate state, not permission to
            // retain the previous page's actions for another 0.65–1.05s.
            self.transitionOriginals = [(self.suppressed ?: @[]) arrayByAddingObjectsFromArray:a.originals ?: @[]];
            [self suppressDestination:b.originals];
            if (!b) { [self clear]; [outgoing removeFromSuperview]; }
            else if (!transition.isInteractive && !SGRReduceMotion())
                [self beginNavigationMorphTo:b outgoing:outgoing ?: [[UIView alloc] initWithFrame:self.host.bounds]];
            else [UIView performWithoutAnimation:^{ [self applyState:b animated:NO]; }];
            __weak id<UIViewControllerTransitionCoordinator> weakTransition = transition;
            BOOL registered = [transition animateAlongsideTransition:nil completion:^(id<UIViewControllerTransitionCoordinatorContext> context) {
                if (self.handled != weakTransition || self.transitionTarget != to) return;
                self.running = NO; self.transitionTarget = nil; self.transitionOriginals = nil; self.host.userInteractionEnabled = YES;
                UIViewController *selected = context.isCancelled ? from : to;
                SGRHeaderHostState *latest = [self stateFor:selected root:root];
                if (context.isCancelled || !latest || ![self matchesButtons:latest]) [self stopNavigationMorph];
                if (!self.motion) [UIView performWithoutAnimation:^{ [self applyState:latest animated:NO]; }];
                [self suppress:latest.originals ?: @[]]; [self schedule];
            }];
            if (registered) return;
            self.running = NO; self.transitionTarget = nil; self.transitionOriginals = nil; self.host.userInteractionEnabled = YES;
        }
    }
    UIViewController *top = self.transitionTarget ?: navigation.topViewController;
    SGRHeaderHostState *state = [self stateFor:top root:root];
    self.pushedPage = nil; self.pushSource = nil;
    if (!state) { [self clear]; return; }
    [self ensureHost:root];
    if (self.motion && [self matchesButtons:state]) return;
    if (self.motion) {
        // A late fragment update is authoritative. Drop the old transition
        // immediately, rather than replaying obsolete glyphs at completion.
        [self stopNavigationMorph];
        [self suppressDestination:state.originals];
        [UIView performWithoutAnimation:^{ [self applyState:state animated:NO]; }];
        return;
    }
    BOOL animate = !self.host.hidden;
    self.host.userInteractionEnabled = !self.running;
    BOOL pageChanged = self.lastPage != state.page;
    BOOL buttonsChanged = ![self matchesButtons:state];
    [self suppressDestination:state.originals];
    UIView *outgoing = self.running ? nil : [self takeTransfer];
    if (outgoing) [self beginNavigationMorphTo:state outgoing:outgoing];
    else if (self.running && !animate && !transition.isInteractive && !SGRReduceMotion())
        [self beginNavigationMorphTo:state outgoing:[[UIView alloc] initWithFrame:self.host.bounds]];
    else if (animate && (pageChanged || (buttonsChanged && !state.playlistGroup))) [self beginNavigationMorphTo:state];
    else [self applyState:state animated:animate && state.playlistGroup && !self.running];
    sg_lastNavigationHeader = self;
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
- (void)dealloc {
    [self restoreOriginalsExcept:@[]];
    [self.host removeFromSuperview];
}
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
    SGRHeaderMorphCoordinator *coordinator = objc_getAssociatedObject(page, &kLocalHeaderKey) ?: objc_getAssociatedObject(navigation, &kHeaderMorphKey);
    if (!coordinator.host || coordinator.host.hidden) return NO;
    for (UIView *view in coordinator.suppressed) if ([view isDescendantOfView:page]) return YES;
    return NO;
}
void SGRHeaderHostCaptureLocalControls(UIView *page) {
    if (!page) return;
    SGRHeaderMorphCoordinator *coordinator = objc_getAssociatedObject(page, &kLocalHeaderKey);
    [coordinator captureTransfer];
}
void SGRHeaderHostEndLocalControls(UIView *page) {
    if (!page) return;
    SGRHeaderMorphCoordinator *coordinator = objc_getAssociatedObject(page, &kLocalHeaderKey);
    [coordinator clear];
    objc_setAssociatedObject(page, &kLocalHeaderKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [sg_lastNavigationHeader schedule];
}
void SGRHeaderHostSetLocalControls(UIView *page, UIView *back, NSArray<UIView *> *trailing) {
    if (!page || !headerHostOn()) return;
    SGRHeaderMorphCoordinator *coordinator = objc_getAssociatedObject(page, &kLocalHeaderKey);
    if (!coordinator) {
        coordinator = [SGRHeaderMorphCoordinator new]; coordinator.localRoot = page;
        objc_setAssociatedObject(page, &kLocalHeaderKey, coordinator, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    SGRHeaderHostSetControls(page, back, trailing, nil);
}
void SGRHeaderHostSetControls(UIView *page, UIView *back, NSArray<UIView *> *trailing, UIView *group) {
    if (!page || !headerHostOn()) return;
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
    if (!page || !headerHostOn()) return;
    SGRHeaderMorphCoordinator *coordinator = objc_getAssociatedObject(page, &kLocalHeaderKey) ?: headerCoordinator(SGRNavigationOf(page));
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

- (void)viewWillDisappear:(BOOL)animated {
    SGRHeaderMorphCoordinator *morph = objc_getAssociatedObject(self, &kHeaderMorphKey);
    [morph captureTransfer];
    %orig;
}
- (void)viewDidDisappear:(BOOL)animated {
    %orig;
    SGRHeaderMorphCoordinator *morph = objc_getAssociatedObject(self, &kHeaderMorphKey);
    morph.running = NO; morph.transitionTarget = nil; morph.transitionOriginals = nil;
    [morph clear];
}

- (void)viewDidLayoutSubviews {
    %orig;
    keepStack((UINavigationController *)self);
}

// The top page changes inside these, before anything is drawn.
- (void)pushViewController:(UIViewController *)controller animated:(BOOL)animated {
    UINavigationController *navigation = (UINavigationController *)self;
    SGRHeaderMorphCoordinator *morph = headerCoordinator(navigation);
    if (animated) [morph preparePushTo:controller];
    %orig;
    SGRSyncBarBlur(navigation);
    [morph schedule];
}

- (UIViewController *)popViewControllerAnimated:(BOOL)animated {
    UIViewController *popped = %orig;
    SGRSyncBarBlur((UINavigationController *)self);
    tryHeaderMorph((UINavigationController *)self);
    return popped;
}

- (void)setViewControllers:(NSArray<UIViewController *> *)controllers animated:(BOOL)animated {
    %orig;
    SGRSyncBarBlur((UINavigationController *)self);
    tryHeaderMorph((UINavigationController *)self);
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
