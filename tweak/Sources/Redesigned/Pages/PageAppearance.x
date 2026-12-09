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
static char kHeaderMorphKey, kHostGlassKey, kHostDimKey, kHostSortMorphGlassKey, kHeaderControlsKey, kHeaderAvatarKey;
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
static BOOL liveHeaderButton(SGRMirrorButton *button) {
    return button && button.source && !button.hidden && button.alpha > 0.01 && button.bounds.size.width > 1;
}
static UIImageView *headerGlyph(UIView *source) {
    if ([source isKindOfClass:SGRMirrorButton.class]) return SGRPinnedHeaderGlyph((SGRMirrorButton *)source);
    return (UIImageView *)SGFirstView(source, ^BOOL(UIView *view) {
        return [view isKindOfClass:UIImageView.class] && ((UIImageView *)view).image && !view.hidden
            && view.alpha > 0.01 && CGRectGetWidth(view.bounds) > 1;
    });
}

static CGRect hostedFrame(UIView *source, UIView *page, UIView *host, BOOL liveY) {
    // The page can be halfway through a horizontal push. The toolbar's
    // model positions stay in the navigation controller's coordinates.
    CGRect local = SGFrameIn(source, page);
    local.origin.y = liveY ? CGRectGetMinY(SGFrameIn(source, host)) :
        [host convertPoint:CGPointMake(0, host.window.safeAreaInsets.top) fromView:host.window].y;
    return local;
}

static SGRHeaderHostState *headerHostState(UIView *page, UIView *host) {
    if (!page.window || page.window != host.window || fabs(page.bounds.size.width - host.bounds.size.width) > 2) return nil;
    SGRHeaderControls *controls = objc_getAssociatedObject(page, &kHeaderControlsKey);
    UIView *back = controls.back;
    UIView *holder = controls.group;
    NSMutableArray<UIView *> *right = [NSMutableArray array];
    if (controls) {
        if (back.hidden || back.alpha < 0.01) back = nil;
        for (UIView *view in controls.trailing.allObjects)
            if (view.window == page.window && !view.hidden && view.alpha > 0.01 && [view isDescendantOfView:page])
                [right addObject:view];
        if (holder.hidden) holder = nil;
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
        if (!SGRIsAvatar(button) && !headerGlyph(button)) return nil;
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
@end
@implementation SGRHeaderAvatar
@end

// Only the navigation host owns this clock. Scroll-driven Sort retains its
// existing morph and interactive pops stay on UIKit's coordinator.
@interface SGRHeaderNavigationMotion : NSObject {
@public
    CGRect fromGroup, toGroup;
    CGFloat fromGroupAlpha, toGroupAlpha;
    CGRect fromFrame[kHeaderSlotCount], toFrame[kHeaderSlotCount];
    CGFloat fromAlpha[kHeaderSlotCount], toAlpha[kHeaderSlotCount];
    CGFloat fromPane[kHeaderSlotCount], toPane[kHeaderSlotCount];
    BOOL swapGlyph[kHeaderSlotCount];
}
@property(nonatomic) CFTimeInterval start, duration;
@property(nonatomic, strong) SGRHeaderHostState *destination;
@property(nonatomic, strong) SGLegacyGlassView *glass;
@end
@implementation SGRHeaderNavigationMotion
@end

// Gaussian blur belongs to the two glyphs, not the live backdrop. The
// filter is optional on old runtimes and removed entirely at rest.
static void headerGlyphBlur(UIImageView *view, CGFloat radius) {
    if (!view) return;
    @try {
        if (radius < 0.1 || SGRReduceTransparency()) {
            if (view.layer.filters.count) view.layer.filters = nil;
            return;
        }
        id filter = view.layer.filters.firstObject;
        if (!filter) {
            filter = SGFilterOfType(@"gaussianBlur");
            if (!filter) return;
            [filter setValue:@(radius) forKey:@"inputRadius"];
            view.layer.filters = @[filter];
        } else {
            [view.layer setValue:@(radius) forKeyPath:@"filters.gaussianBlur.inputRadius"];
        }
    } @catch (__unused NSException *exception) {}
}

static CGRect headerMotionFrame(CGRect a, CGRect b, CGFloat t) {
    CGFloat w = MAX(1, SGRHeaderMotionMix(a.size.width,b.size.width,t));
    CGFloat h = MAX(1, SGRHeaderMotionMix(a.size.height,b.size.height,t));
    CGFloat right = SGRHeaderMotionMix(CGRectGetMaxX(a),CGRectGetMaxX(b),t);
    CGFloat midY = SGRHeaderMotionMix(CGRectGetMidY(a),CGRectGetMidY(b),t);
    return CGRectMake(right-w,midY-h/2,w,h);
}

@interface SGRHeaderMorphCoordinator : NSObject
@property(nonatomic, weak) UINavigationController *navigation;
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
@property(nonatomic, weak) UIViewController *loadingPage;
@property(nonatomic, weak) UIViewController *pushedPage;
@property(nonatomic, strong) SGRHeaderHostState *pushSource;
@property(nonatomic) BOOL lastPlaylistGroup, lastGrouped;
@property(nonatomic, strong) SGRHeaderNavigationMotion *motion;
@property(nonatomic, strong) CADisplayLink *motionLink;
- (void)beginNavigationMorphTo:(SGRHeaderHostState *)state;
- (void)stopNavigationMorph;
- (void)applyState:(SGRHeaderHostState *)state animated:(BOOL)animated;
- (void)refresh;
- (void)schedule;
- (void)preparePushTo:(UIViewController *)destination;
- (void)clear;
@end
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
- (void)clear {
    [self stopNavigationMorph];
    [self restoreOriginalsExcept:@[]];
    self.host.hidden = YES;
    self.host.alpha = 1;
    self.loadingPage = nil;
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
        NSMutableArray *panes = [NSMutableArray array], *slots = [NSMutableArray array];
        for (NSUInteger i = 0; i < kHeaderSlotCount; i++) {
            UIView *pane = [UIView new]; pane.userInteractionEnabled = NO; pane.accessibilityElementsHidden = YES;
            [self.host addSubview:pane]; [panes addObject:pane];
        }
        self.trailingPane = [UIView new];
        self.trailingPane.accessibilityIdentifier = @"Vitrine.SharedNavigationTrailingGlass";
        self.trailingPane.userInteractionEnabled = NO;
        self.trailingPane.accessibilityElementsHidden = YES;
        [self.host addSubview:self.trailingPane];
        for (NSUInteger i = 0; i < kHeaderSlotCount; i++) {
            SGRHeaderHostSlot *slot = [SGRHeaderHostSlot new];
            [slot addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
            [self.host addSubview:slot]; [slots addObject:slot];
        }
        self.panes = panes; self.slots = slots;
    }
    // Keep the toolbar above the stack's transition view.
    UIView *container = root.superview;
    if (container) {
        NSUInteger index = [container.subviews indexOfObjectIdenticalTo:root];
        if (index + 1 >= container.subviews.count || container.subviews[index+1] != self.host)
            [container insertSubview:self.host aboveSubview:root];
    } else if (self.host.superview != root) {
        [root addSubview:self.host];
    }
    CGRect frame = container ? [root convertRect:root.bounds toView:container] : root.bounds;
    if (!CGRectEqualToRect(self.host.frame, frame)) self.host.frame = frame;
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
    BOOL usesMenu = (pinned && slot != self.slots.firstObject) ||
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
    for (UIView *page in self.pages.allObjects) {
        if (page != view && ![page isDescendantOfView:view]) continue;
        CGFloat area = page.bounds.size.width * page.bounds.size.height;
        if (area < bestArea) continue;
        SGRHeaderHostState *candidate = headerHostState(page, root);
        if (candidate) { best = candidate; bestArea = area; }
    }
    return best ?: headerHostState(view, root);
}
- (UIImage *)imageForAvatar:(UIView *)source {
    // The avatar can be an image or Spotify's initials and background views.
    // Render its own contents with the toolbar's temporary mask removed.
    SGRHeaderSuppression *prior = [self.originalAppearance objectForKey:source];
    CALayer *layer = source.layer;
    CALayer *mask = layer.mask;
    CGRect bounds = source.bounds;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (mask && mask == prior.emptyMask) layer.mask = prior.originalMask;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:bounds.size];
    UIImage *image = [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        CGContextTranslateCTM(context.CGContext, -bounds.origin.x, -bounds.origin.y);
        [layer renderInContext:context.CGContext];
    }];
    if (layer.mask != mask) layer.mask = mask;
    [CATransaction commit];

    // Keep the same UIImage when a layout pass redraws an unchanged avatar.
    SGRHeaderAvatar *cached = objc_getAssociatedObject(source, &kHeaderAvatarKey);
    CGDataProviderRef provider = image.CGImage ? CGImageGetDataProvider(image.CGImage) : NULL;
    NSData *pixels = provider ? CFBridgingRelease(CGDataProviderCopyData(provider)) : nil;
    if ([pixels isEqual:cached.pixels]) return cached.image;
    if (!cached) {
        cached = [SGRHeaderAvatar new];
        objc_setAssociatedObject(source, &kHeaderAvatarKey, cached, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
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
    CGFloat groupAlpha = state.primaryGroup.count ? 1 : 0;
    BOOL changed = !CGRectEqualToRect(rightPane.frame, groupFrame) || fabs(rightPane.alpha - groupAlpha) > 0.001;
    for (NSUInteger i = 0; i < kHeaderSlotCount; i++) {
        SGRHeaderHostSlot *slot = self.slots[i];
        id candidate = state.buttons[i];
        UIView *source = candidate == NSNull.null ? nil : candidate;
        target.frames[i] = source ? state.frames[i].CGRectValue : slot.frame;
        if (!source && i && state.primaryGroup.count) target.frames[i] = state.frames[state.primaryGroup.lastIndex].CGRectValue;
        target.alphas[i] = source ? source.alpha : 0;
        target.paneAlphas[i] = [state.primaryGroup containsIndex:i] ? 0 : target.alphas[i];
        if (fabs(self.panes[i].alpha - target.paneAlphas[i]) > 0.001) changed = YES;
        if (!CGRectEqualToRect(slot.frame, target.frames[i]) || fabs(slot.alpha - target.alphas[i]) > 0.001) changed = YES;
        if (source) {
            BOOL avatar = SGRIsAvatar(source);
            UIImageView *glyph = avatar ? nil : headerGlyph(source);
            UIImage *image = avatar ? [self imageForAvatar:source] : glyph.image;
            UIColor *tint = glyph.tintColor;
            CGRect glyphFrame = avatar ? (CGRect){CGPointZero, source.bounds.size} :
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
    [self.motionLink invalidate];
    self.motionLink = nil;
    self.motion.glass.geometryTransitionActive = NO;
    self.motion = nil;
    for (SGRHeaderHostSlot *slot in self.slots) {
        headerGlyphBlur(slot.glyph, 0);
        headerGlyphBlur(slot.previousGlyph, 0);
        slot.glyph.alpha = 1;
        slot.previousGlyph.alpha = 0;
        slot.previousGlyph.image = nil;
    }
}
- (void)tickNavigationMorph:(CADisplayLink *)link {
    SGRHeaderNavigationMotion *m = self.motion;
    if (!m || !self.navigation || !self.host.window || !headerHostOn()) { [self clear]; return; }
    CGFloat t = SGRHeaderMotionClamp((link.timestamp-m.start)/m.duration);
    CGFloat spring = SGRHeaderMotionSpring(t);
    CGFloat swell = SGRHeaderMotionSwell(t);
    CGFloat outgoing = SGRHeaderMotionOutgoing(t), incoming = SGRHeaderMotionIncoming(t);
    [UIView performWithoutAnimation:^{
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        CGRect frame = headerMotionFrame(m->fromGroup,m->toGroup,spring);
        // The reference briefly inflates the capsule. Keep our established
        // right anchor even at peak expansion (no movement towards the edge).
        if (m->fromGroupAlpha > 0 && m->toGroupAlpha > 0) {
            CGFloat extraW = MIN(12, MAX(m->fromGroup.size.width,m->toGroup.size.width)*0.07)*swell;
            CGFloat extraH = 7*swell;
            frame.origin.x -= extraW; frame.size.width += extraW;
            frame.origin.y -= extraH/2; frame.size.height += extraH;
        }
        self.trailingPane.frame = frame;
        self.trailingPane.alpha = SGRHeaderMotionMix(m->fromGroupAlpha,m->toGroupAlpha,SGRHeaderMotionEase(t));
        UIView *glass = SGRGlassFillBox(self.trailingPane, &kHostGlassKey, NO);
        SGRDarkenGlass(glass, &kHostDimKey, frame.size.height/2, SGRBarDim);
        [glass layoutIfNeeded];
        for (NSUInteger i=0; i<kHeaderSlotCount; i++) {
            SGRHeaderHostSlot *slot = self.slots[i];
            UIView *pane = self.panes[i];
            if (!m->fromAlpha[i] && !m->toAlpha[i]) continue;
            slot.frame = headerMotionFrame(m->fromFrame[i],m->toFrame[i],spring);
            pane.frame = slot.frame;
            pane.alpha = SGRHeaderMotionMix(m->fromPane[i],m->toPane[i],SGRHeaderMotionEase(t));
            if (pane.alpha > 0) {
                UIView *g = SGRGlassFillBox(pane, &kHostGlassKey, NO);
                SGRDarkenGlass(g, &kHostDimKey, pane.bounds.size.height/2, SGRBarDim);
            }
            if (m->swapGlyph[i]) {
                slot.alpha = 1;
                slot.previousGlyph.alpha = m->fromAlpha[i]*outgoing;
                slot.glyph.alpha = m->toAlpha[i]*incoming;
                headerGlyphBlur(slot.previousGlyph, SGRHeaderMotionOldBlur(t));
                headerGlyphBlur(slot.glyph, SGRHeaderMotionNewBlur(t));
            } else {
                slot.alpha = SGRHeaderMotionMix(m->fromAlpha[i],m->toAlpha[i],SGRHeaderMotionEase(t));
            }
        }
        [CATransaction commit];
    }];
    if (t >= 1 || SGRReduceMotion()) {
        SGRHeaderHostState *end = m.destination;
        [self stopNavigationMorph];
        [UIView performWithoutAnimation:^{ [self applyState:end animated:NO]; }];
        [self schedule];
    }
}
- (void)beginNavigationMorphTo:(SGRHeaderHostState *)state {
    if (!state || self.host.hidden || SGRReduceMotion()) { [self applyState:state animated:NO]; return; }
    SGRHeaderNavigationMotion *previous = self.motion;
    SGRHeaderNavigationMotion *m = [SGRHeaderNavigationMotion new];
    m.duration = previous ? MAX(0.26, previous.duration-(CACurrentMediaTime()-previous.start)) : SGRHeaderMotionDuration;
    m.destination = state;
    m->fromGroup = self.trailingPane.frame; m->fromGroupAlpha = self.trailingPane.alpha;
    NSMutableArray<UIImageView *> *old = [NSMutableArray arrayWithCapacity:kHeaderSlotCount];
    for (NSUInteger i=0; i<kHeaderSlotCount; i++) {
        SGRHeaderHostSlot *slot = self.slots[i];
        m->fromFrame[i] = slot.frame; m->fromPane[i] = self.panes[i].alpha;
        UIImageView *visible = previous && slot.previousGlyph.alpha > slot.glyph.alpha ? slot.previousGlyph : slot.glyph;
        m->fromAlpha[i] = slot.alpha * visible.alpha;
        UIImageView *copy = [[UIImageView alloc] initWithImage:visible.image];
        copy.tintColor = visible.tintColor; copy.frame = visible.frame;
        [old addObject:copy];
    }
    [self stopNavigationMorph];
    // Resolve destination actions once. Then move the existing glass and
    // glyphs through real intermediate frames instead of scaling a bitmap.
    [UIView performWithoutAnimation:^{ [self applyState:state animated:NO]; }];
    m->toGroup = self.trailingPane.frame; m->toGroupAlpha = self.trailingPane.alpha;
    if (!m->fromGroupAlpha) m->fromGroup = m->toGroup;
    if (!m->toGroupAlpha) m->toGroup = m->fromGroup;
    for (NSUInteger i=0; i<kHeaderSlotCount; i++) {
        SGRHeaderHostSlot *slot = self.slots[i];
        m->toFrame[i] = slot.frame; m->toAlpha[i] = slot.alpha; m->toPane[i] = self.panes[i].alpha;
        if (!m->fromAlpha[i]) {
            m->fromFrame[i] = m->toFrame[i];
            if (i && m->fromGroupAlpha) {
                m->fromFrame[i].origin.x = CGRectGetMaxX(m->fromGroup)-m->fromFrame[i].size.width;
            }
        }
        if (!m->toAlpha[i] && !i) m->toFrame[i] = m->fromFrame[i];
        UIImageView *copy = old[i];
        m->swapGlyph[i] = !m->fromAlpha[i] || !m->toAlpha[i] ||
            (copy.image != slot.glyph.image && ![copy.image isEqual:slot.glyph.image]) ||
            (copy.tintColor != slot.glyph.tintColor && ![copy.tintColor isEqual:slot.glyph.tintColor]);
        if (m->swapGlyph[i]) {
            slot.previousGlyph.image = copy.image; slot.previousGlyph.tintColor = copy.tintColor;
            slot.previousGlyph.frame = copy.frame;
        }
        slot.enabled = NO; slot.isAccessibilityElement = NO;
        [slot.layer removeAllAnimations]; [self.panes[i].layer removeAllAnimations];
    }
    [self.trailingPane.layer removeAllAnimations];
    UIView *glass = SGRGlassFillBox(self.trailingPane, &kHostGlassKey, NO);
    if ([glass isKindOfClass:SGLegacyGlassView.class]) {
        m.glass = (SGLegacyGlassView *)glass;
        [glass layoutIfNeeded];
        m.glass.geometryTransitionActive = YES;
    }
    self.motion = m;
    m.start = CACurrentMediaTime();
    self.motionLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(tickNavigationMorph:)];
    [self.motionLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    // Render the initial state immediately, before the next compositor frame.
    [self tickNavigationMorph:self.motionLink];
}
- (void)preparePushTo:(UIViewController *)destination {
    UINavigationController *navigation = self.navigation;
    if (!self.host || self.host.hidden || !navigation.viewIfLoaded.window) return;
    self.pushSource = [self stateFor:navigation.topViewController root:navigation.view];
    self.pushedPage = self.pushSource ? destination : nil;
}
- (SGRHeaderHostState *)loadingStateForRoot:(UIView *)root from:(SGRHeaderHostState *)source {
    if (!source.primaryGroup.count) return nil;
    // Spotify can mount an empty page template before the actual toolbar
    // arrives. Keep the existing glass moving while its actions are loaded.
    CGFloat side = SGRGlassCircleSize;
    CGRect frame = CGRectMake(CGRectGetWidth(root.bounds)-SGRSideMargin-side, CGRectGetMinY(source.groupFrame), side, side);
    NSValue *compact = [NSValue valueWithCGRect:frame];
    SGRHeaderHostState *state = [SGRHeaderHostState new];
    NSMutableArray *buttons = [NSMutableArray arrayWithCapacity:kHeaderSlotCount];
    NSMutableArray *frames = [NSMutableArray arrayWithObject:[NSValue valueWithCGRect:CGRectZero]];
    for (NSUInteger i = 0; i < kHeaderSlotCount; i++) [buttons addObject:NSNull.null];
    while (frames.count < kHeaderSlotCount) [frames addObject:compact];
    state.buttons = buttons;
    state.frames = frames;
    state.primaryGroup = [NSIndexSet indexSetWithIndex:1];
    state.groupFrame = frame;
    return state;
}
- (void)waitForToolbarOn:(UIViewController *)page timeout:(NSTimeInterval)timeout {
    self.loadingPage = page;
    __weak SGRHeaderMorphCoordinator *weakSelf = self;
    __weak UIViewController *weakPage = page;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(timeout * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        SGRHeaderMorphCoordinator *owner = weakSelf;
        UIViewController *pending = weakPage;
        if (!pending || owner.loadingPage != pending) return;
        owner.loadingPage = nil;
        [owner refresh];
    });
}
- (void)refresh {
    UINavigationController *navigation = self.navigation;
    UIView *root = navigation.viewIfLoaded;
    if (!headerHostOn() || !root.window) { [self clear]; return; }
    if (self.menuSource && (CACurrentMediaTime() < self.menuUntil || menuUsesView(self.menuSource, 0) || navigation.presentedViewController)) {
        [self clear]; [self checkMenuLater]; return;
    }
    self.menuSource = nil;
    if (self.motion && !self.motion.destination.page && self.loadingPage) {
        // A lazy playlist may publish its controls before the compact
        // loading morph ends. Continue from the visible geometry, not from
        // the start or an empty second full-length animation.
        SGRHeaderHostState *ready = [self stateFor:self.loadingPage root:root];
        if (ready) {
            [self suppress:[(self.suppressed ?: @[]) arrayByAddingObjectsFromArray:ready.originals]];
            self.loadingPage = nil;
            [self beginNavigationMorphTo:ready];
        }
    }
    if (self.running || self.motion) return;
    id<UIViewControllerTransitionCoordinator> transition = navigation.transitionCoordinator;
    if (transition && transition.isAnimated && self.handled != transition) {
        UIViewController *from = [transition viewControllerForKey:UITransitionContextFromViewControllerKey];
        UIViewController *to = [transition viewControllerForKey:UITransitionContextToViewControllerKey];
        if (from && to && from != to && (to.navigationController == navigation || from.navigationController == navigation)) {
            [to.viewIfLoaded layoutIfNeeded];
            SGRHeaderHostState *a = to == self.pushedPage ? self.pushSource : nil;
            if (!a) a = [self stateFor:from root:root];
            SGRHeaderHostState *b = [self stateFor:to root:root];
            self.pushSource = nil;
            self.pushedPage = nil;
            if (!a && !b) { [self clear]; return; }
            SGRHeaderHostState *loading = b ? nil : [self loadingStateForRoot:root from:a];
            [self ensureHost:root]; self.handled = transition; self.running = YES;
            [self applyState:a ?: b animated:NO];
            if (!a) self.host.alpha = 0;
            [self suppress:[(a.originals ?: @[]) arrayByAddingObjectsFromArray:b.originals ?: @[]]];
            self.host.userInteractionEnabled = NO;
            BOOL independent = a && (b || loading) && !transition.isInteractive && !SGRReduceMotion();
            BOOL registered = [transition animateAlongsideTransition:^(__unused id<UIViewControllerTransitionCoordinatorContext> context) {
                if (!independent && (b || loading)) [self applyState:b ?: loading animated:NO];
                self.host.alpha = (b || loading) ? 1 : 0;
            } completion:^(id<UIViewControllerTransitionCoordinatorContext> context) {
                self.running = NO; self.host.userInteractionEnabled = YES; self.host.alpha = 1;
                SGRHeaderHostState *end = context.isCancelled ? a : b;
                if (context.isCancelled) [self stopNavigationMorph];
                if (!context.isCancelled && loading) {
                    SGRHeaderHostState *ready = [self stateFor:to root:root];
                    if (ready) {
                        self.loadingPage = nil;
                        [self suppress:ready.originals];
                        if (self.motion && !self.motion.destination.page) [self beginNavigationMorphTo:ready];
                        else if (!self.motion) [self applyState:ready animated:NO];
                    } else {
                        [self waitForToolbarOn:to timeout:0.65];
                        [self suppress:@[]];
                    }
                } else {
                    self.loadingPage = nil;
                    if (!self.motion) [self applyState:end animated:NO];
                    [self suppress:end.originals];
                }
                [self schedule];
            }];
            if (independent) {
                if (loading) self.loadingPage = to;
                [self beginNavigationMorphTo:b ?: loading];
            }
            if (registered) return;
            self.running = NO; self.host.userInteractionEnabled = YES; self.host.alpha = 1;
            // Spotify may already be running its animator when it publishes
            // this coordinator. Continue the toolbar transition independently.
            if (b) {
                if (!independent) [self beginNavigationMorphTo:b];
                [self suppress:b.originals];
                return;
            }
            if (loading) {
                if (!independent) [self beginNavigationMorphTo:loading];
                [self waitForToolbarOn:to timeout:MAX(0.4, transition.transitionDuration) + 0.65];
                return;
            }
        }
    }
    UIViewController *top = navigation.topViewController;
    SGRHeaderHostState *state = [self stateFor:top root:root];
    if (self.pushedPage && self.pushedPage == top) {
        SGRHeaderHostState *loading = state ? nil : [self loadingStateForRoot:root from:self.pushSource];
        self.pushedPage = nil;
        self.pushSource = nil;
        if (loading) {
            [self beginNavigationMorphTo:loading];
            [self restoreOriginalsExcept:@[]];
            [self waitForToolbarOn:top timeout:1.05];
            return;
        }
    }
    if (!state && self.loadingPage && self.loadingPage == top) return;
    self.loadingPage = nil;
    if (!state) { [self clear]; return; }
    BOOL animate = self.host && !self.host.hidden;
    [self ensureHost:root];
    [self suppress:state.originals];
    if (animate && self.lastPage != state.page) [self beginNavigationMorphTo:state];
    else [self applyState:state animated:animate];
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
    [self.motionLink invalidate];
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
    if (!navigation) return NO;
    SGRHeaderMorphCoordinator *coordinator = objc_getAssociatedObject(navigation, &kHeaderMorphKey);
    if (!coordinator.host || coordinator.host.hidden) return NO;
    for (UIView *view in coordinator.suppressed) if (view.superview == page) return YES;
    return NO;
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

- (void)viewDidDisappear:(BOOL)animated {
    %orig;
    SGRHeaderMorphCoordinator *morph = objc_getAssociatedObject(self, &kHeaderMorphKey);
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
