// Library redesign: the search inside the library, the page the header's magnifier opens.
//
// Tree: YourLibrarySearchView holds the same YourLibraryContentView and list
// as the library itself, and over them YourLibrarySearchHeaderView 402x142 -- LiquidGlass.GradientView (the
// scrim) and, at {0, 94}, a SearchHeaderLibraryLayout of two shapes 32pt tall: the field,
// id=Components.Header.UI.Toolbar.SearchField 320x32 r=4, and id=Components.Header.UI.Toolbar.ButtonContainer
// 58x32 r=4 around Cancel. Both already draw Reprise_LiquidGlassKit's LiquidGlass.SearchBarView inside
// themselves, so there is nothing to put behind them: what Spotify's own glass is missing here is the shape.
// They become capsules, which is the shape the Search tab's field has (Redesigned/Navbar/SearchField.x), and
// the scrim goes the way it goes on every other redesigned page.
//
// The header is 142pt and holds no filter chips, so there is nothing here to close up: LibraryHeader.x shrinks
// a header only where chips leave a band behind.
//
// Below iOS 26 the field and Cancel hold no glass of Spotify's (the field a flat #FFFFFF@0.14 box, Cancel a grey
// label), so they get the glass every other search field of the redesign has (SGRGlassFlatBox); Spotify paints
// the field's grey again as it is focused, which SGRRepaint.x keeps clear (sgr_showSearchField). Cancel's label
// stands in a 40pt button at the trailing end of a 48pt box, 8pt in, so its capsule is made inside that button,
// wider than it, and the boxes above stop clipping for it.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Redesigned/Kit/SGRRepaint.h"
#import "Redesigned/Kit/SGRSearchDock.h"
#import "Library.h"

static char kFieldKey, kCancelKey, kCancelButtonKey, kFieldGlassKey, kCancelGlassKey, kSearchDockKey;
static char kDockRestoringKey, kDockCloseRequestKey, kSearchListKey, kListBaseBottomKey, kListAppliedBottomKey;
static char kListBaseIndicatorKey, kListAppliedIndicatorKey;

// Keep Spotify's own top/side insets and keyboard handling. Add only the
// clearance that is still missing at the bottom of the actual result list.
static void restoreSearchList(UIScrollView *list) {
    if (![list isKindOfClass:UIScrollView.class]) return;
    NSNumber *applied = objc_getAssociatedObject(list, &kListAppliedBottomKey);
    NSNumber *base = objc_getAssociatedObject(list, &kListBaseBottomKey);
    UIEdgeInsets inset = list.contentInset;
    if (applied && base && fabs(inset.bottom-applied.doubleValue) < 0.5) {
        inset.bottom = base.doubleValue; list.contentInset = inset;
    }
    applied = objc_getAssociatedObject(list, &kListAppliedIndicatorKey);
    base = objc_getAssociatedObject(list, &kListBaseIndicatorKey);
    inset = list.verticalScrollIndicatorInsets;
    if (applied && base && fabs(inset.bottom-applied.doubleValue) < 0.5) {
        inset.bottom = base.doubleValue; list.verticalScrollIndicatorInsets = inset;
    }
    objc_setAssociatedObject(list, &kListAppliedBottomKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(list, &kListBaseBottomKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(list, &kListAppliedIndicatorKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(list, &kListBaseIndicatorKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void reconcileSearchList(UIView *page, SGRSearchDock *dock) {
    if (!page.window || dock.window != page.window || dock.hidden) return;
    UIView *candidate = SGRFindByIdentifier(page, SGRLibraryListIdentifier, &kSearchListKey);
    if (![candidate isKindOfClass:UIScrollView.class]) return;
    UIScrollView *list = (UIScrollView *)candidate;
    UIEdgeInsets inset = list.contentInset;
    NSNumber *applied = objc_getAssociatedObject(list, &kListAppliedBottomKey);
    NSNumber *base = objc_getAssociatedObject(list, &kListBaseBottomKey);
    if (!base || !applied || fabs(inset.bottom-applied.doubleValue) >= 0.5) {
        base = @(inset.bottom);
        objc_setAssociatedObject(list, &kListBaseBottomKey, base, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    CGFloat automatic = MAX(0, list.adjustedContentInset.bottom-inset.bottom);
    CGFloat clearance = MAX(0, [dock bottomClearanceForView:list]-automatic);
    CGFloat bottom = MAX(base.doubleValue, clearance);
    objc_setAssociatedObject(list, &kListAppliedBottomKey, @(bottom), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (fabs(inset.bottom-bottom) >= 0.5) { inset.bottom = bottom; list.contentInset = inset; }
    inset = list.verticalScrollIndicatorInsets;
    applied = objc_getAssociatedObject(list, &kListAppliedIndicatorKey);
    base = objc_getAssociatedObject(list, &kListBaseIndicatorKey);
    if (!base || !applied || fabs(inset.bottom-applied.doubleValue) >= 0.5) {
        base = @(inset.bottom);
        objc_setAssociatedObject(list, &kListBaseIndicatorKey, base, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    bottom = MAX(base.doubleValue, clearance);
    objc_setAssociatedObject(list, &kListAppliedIndicatorKey, @(bottom), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (fabs(inset.bottom-bottom) >= 0.5) { inset.bottom = bottom; list.verticalScrollIndicatorInsets = inset; }
}

// Room Cancel's capsule takes beside its label on each side, and its height (the field's). The capsule keeps kEdgeInset
// from the screen's edge (the header's own inset) and kFieldGap from the field, so it narrows and slides in before it
// reaches past either (the 60pt capsule ended at 392 on a 390pt screen).
static const CGFloat kCancelPadding = 10, kCancelHeight = 32, kEdgeInset = 8, kFieldGap = 6;

static UIView *childNamed(UIView *host, NSString *marker) {
    for (UIView *sub in host.subviews) {
        if (SGClassNamed(sub.class, marker)) return sub;
    }
    return nil;
}

static void capsule(UIView *shape) {
    CGFloat height = shape.bounds.size.height;
    if (height < 24) return;
    CALayer *layer = shape.layer;
    if (layer.cornerRadius != height / 2) layer.cornerRadius = height / 2;
    if (layer.cornerCurve != kCACornerCurveContinuous) layer.cornerCurve = kCACornerCurveContinuous;
    if (!layer.masksToBounds) layer.masksToBounds = YES;
}

// The field and Cancel on glass, below iOS 26.
static void glassSearch(UIView *page, UIView *field, UIView *cancel) {
    CGFloat fieldMaxX = 0;
    if (field) {
        if (sgr_showSearchField != field) sgr_showSearchField = field;
        UIView *glass = SGRGlassFlatBox(field, &kFieldGlassKey, NO);
        // Spotify grows the field from its collapsed size to the full row as the page opens, and the page's own
        // pass does not run again for that: the glass made at the collapsed size stayed 50pt wide in the middle of
        // a 318pt field. It follows the field's bounds itself.
        if (glass) {
            UIViewAutoresizing follow = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            if (glass.autoresizingMask != follow) glass.autoresizingMask = follow;
            if (!CGRectEqualToRect(glass.frame, field.bounds)) glass.frame = field.bounds;
        }
        fieldMaxX = CGRectGetMaxX([field.superview convertRect:field.frame toView:page]);
    }
    UIView *button = cancel ? SGRFindByIdentifier(cancel, @"Components.Header.UI.Toolbar.Button", &kCancelButtonKey) : nil;
    if (!button || button.bounds.size.width < 1 || button.bounds.size.height < 1) return;
    // Cancel's boxes clip to their own bounds, and the capsule is wider than the button.
    SGRUnclipUpTo(button, ^BOOL(UIView *v) { return v.superview == page || v.superview == field.superview; });
    // The capsule's width: the label's with its padding, but no wider than the room between the field and the
    // screen's edge. Its centre then goes where it ends kEdgeInset from the edge; the button (and the capsule
    // inside it) is moved by the difference, so the label stays in the middle of its capsule.
    CGFloat pageWidth = page.bounds.size.width;
    CGFloat width = button.bounds.size.width + 2 * kCancelPadding;
    if (fieldMaxX > 0) width = MIN(width, pageWidth - kEdgeInset - (fieldMaxX + kFieldGap));
    width = MAX(width, button.bounds.size.width);
    CGFloat buttonMid = [button.superview convertPoint:button.center toView:page].x;
    CGFloat shift = (pageWidth - kEdgeInset - width / 2) - buttonMid;
    if (fabs(shift - button.transform.tx) > 0.5 || button.transform.ty != 0) {
        button.transform = CGAffineTransformMakeTranslation(shift, 0);
    }
    SGRGlassCapsuleInside(button, &kCancelGlassKey, CGSizeMake(width, kCancelHeight), NO);
}

static BOOL dockLibraryField(UIView *page, UIView *header, UIView *field, UIView *cancel) {
    if (objc_getAssociatedObject(page, &kSearchDockKey)) return YES;
    if (![field isKindOfClass:UITextField.class] || !field.window) return NO;
    UIView *button = SGRFindByIdentifier(cancel, @"Components.Header.UI.Toolbar.Button", &kCancelButtonKey);
    if (![button isKindOfClass:UIControl.class] || !((UIControl *)button).allControlEvents) return NO;
    __weak UIControl *nativeCancel = (UIControl *)button;
    __weak UIView *weakPage = page;
    SGRSearchDock *dock = [SGRSearchDock showField:(UITextField *)field close:^{
        UIView *live = weakPage;
        if (!live) return;
        objc_setAssociatedObject(live, &kDockCloseRequestKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (!SGRSendSearchAction(nativeCancel)) {
            objc_setAssociatedObject(live, &kDockCloseRequestKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            return;
        }
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8*NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            UIView *still = weakPage;
            if (still) objc_setAssociatedObject(still, &kDockCloseRequestKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        });
    }];
    if (!dock) return NO;
    objc_setAssociatedObject(page, &kSearchDockKey, dock, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    BOOL restoring = [objc_getAssociatedObject(page, &kDockRestoringKey) boolValue];
    objc_setAssociatedObject(page, &kDockRestoringKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    __weak SGRSearchDock *weakDock = dock;
    dock.geometryChanged = ^{ reconcileSearchList(weakPage, weakDock); };
    [dock enableLibraryKeyboardParkingForPage:page restoring:restoring];
    reconcileSearchList(page, dock);
    sgr_showSearchField = field;
    field.backgroundColor = UIColor.clearColor;
    field.layer.cornerRadius = 0;
    ((UIView *)objc_getAssociatedObject(field, &kFieldGlassKey)).hidden = YES;
    cancel.alpha = 0;
    // Keep Spotify's scroll geometry and header ownership. The empty
    // search toolbar should neither draw over results nor receive touches.
    header.alpha = 0;
    return YES;
}

%hook _TtC28YourLibrary_YourLibraryXImpl21YourLibrarySearchView
- (void)didMoveToWindow {
    %orig;
    UIView *page = (UIView *)self;
    if (page.window) { [page setNeedsLayout]; return; }
    SGRSearchDock *dock = objc_getAssociatedObject(page, &kSearchDockKey);
    if (dock) {
        BOOL explicitClose = [objc_getAssociatedObject(page, &kDockCloseRequestKey) boolValue];
        objc_setAssociatedObject(page, &kDockRestoringKey, explicitClose ? nil : @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(page, &kDockCloseRequestKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        restoreSearchList((UIScrollView *)SGRFindByIdentifier(page, SGRLibraryListIdentifier, &kSearchListKey));
        if (explicitClose) [dock restoreFieldVertically];
        else [dock restoreField];
    }
    objc_setAssociatedObject(page, &kSearchDockKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    UIView *header = childNamed(page, @"YourLibrarySearchHeaderView");
    header.alpha = 1;
    SGRFindByIdentifier(header, @"Components.Header.UI.Toolbar.ButtonContainer", &kCancelKey).alpha = 1;
}
- (void)layoutSubviews {
    %orig;
    UIView *header = childNamed((UIView *)self, @"YourLibrarySearchHeaderView");
    if (!header) return;
    SGRLibraryClearScrim(header);
    SGRSearchDock *dock = objc_getAssociatedObject(self, &kSearchDockKey);
    if (dock) {
        reconcileSearchList((UIView *)self, dock);
        header.alpha = 0;
        return;
    }
    UIView *field = SGRFindByIdentifier(header, @"Components.Header.UI.Toolbar.SearchField", &kFieldKey);
    UIView *cancel = SGRFindByIdentifier(header, @"Components.Header.UI.Toolbar.ButtonContainer", &kCancelKey);
    if (dockLibraryField((UIView *)self, header, field, cancel)) return;
    if (SGBelowiOS26()) {
        glassSearch((UIView *)self, field, cancel);
    } else {
        capsule(field);
        capsule(cancel);
    }

    // The first pass the field had a size on: before that there is no shape to report.
    static BOOL logged;
    if (!logged && field.bounds.size.height > 1) {
        logged = YES;
        SGLog(@"redesign library: search field %@ at r=%.1f, cancel %@", NSStringFromCGRect(field.bounds),
              field.layer.cornerRadius, cancel ? @"a capsule too" : @"not found");
    }
}
%end

%ctor {
    if (!SGRedesignedUI()) return;
    %init;
    SGRequireClasses(@[@"_TtC28YourLibrary_YourLibraryXImpl21YourLibrarySearchView"]);
}
