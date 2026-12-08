// Redesign: "Find on this page" (Liked Songs and any other playlist). It is the plain system UISearchBar
// (id=PL.SearchViewController.SearchBar), not one of Spotify's Encore fields, and its field is a flat
// _UISearchBarSearchFieldBackgroundView, bg=#767680@0.24 r=10. It becomes a glass
// capsule like the redesign's other search fields (Navbar/SearchField.x). The bar's own backing (_UISearchBarBackground,
// the grey or black strip behind the field) is drawn by nothing and Cancel, once the field is focused, is a glass
// capsule too, so the field and Cancel float over the page.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Redesigned/Kit/SGRSearchDock.h"
#import "Playlist.h"

static char kBoxKey, kGlassKey, kGlassDimKey, kCancelGlassKey, kCancelDimKey;

// Room Cancel's capsule takes past its button on each side.
static const CGFloat kCancelPadding = 6;

// The search field's own background view: Apple's private class, found by name since its identifier is
// nothing and its class isn't exported to link against.
static UIView *searchFieldBoxIn(UIView *bar) {
    UIView *cached = objc_getAssociatedObject(bar, &kBoxKey);
    if (cached && cached.superview) return cached;
    UIView *found = SGFirstView(bar, ^BOOL(UIView *v) {
        return SGClassNamed(v.class, @"SearchBarSearchFieldBackgroundView");
    });
    if (found) objc_setAssociatedObject(bar, &kBoxKey, found, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return found;
}

// Cancel: the bar's button outside the field (the clear and bookmark buttons are inside it). UIKit builds it when the field
// is focused, as a private UIButton subclass, so it is told by being a button the field does not hold.
static UIView *cancelIn(UIView *bar, UIView *box) {
    // The field is the box's parent (the text field holding the background, the magnifier and the clear button).
    UIView *field = box.superview != bar ? box.superview : box;
    __block UIView *found = nil;
    SGFirstView(bar, ^BOOL(UIView *v) {
        if (![v isKindOfClass:UIButton.class] || v.bounds.size.width < 1 || v.bounds.size.width > 140) return NO;
        if (field && [v isDescendantOfView:field]) return NO;
        found = v;
        return found != nil;
    });
    return found;
}

// The strip UIKit draws behind a search bar: faded out rather than hidden, which UIKit sets back.
static void clearBackdrop(UIView *bar) {
    for (UIView *sub in bar.subviews) {
        if (SGClassNamed(sub.class, @"SearchBarBackground") && sub.alpha != 0) sub.alpha = 0;
    }
}

%hook SPTSearchBar
- (void)layoutSubviews {
    %orig;
    UIView *bar = (UIView *)self;
    if (![bar.accessibilityIdentifier isEqualToString:@"PL.SearchViewController.SearchBar"]) return;
    UIView *box = searchFieldBoxIn(bar);
    UIView *lens = SGRGlassFlatBox(box, &kGlassKey, NO);
    SGRDarkenGlass(lens, &kGlassDimKey, box.bounds.size.height / 2, SGRBarDim);
    clearBackdrop(bar);
    UIView *cancel = cancelIn(bar, box);
    if (cancel && box) {
        SGRUnclipUpTo(cancel, ^BOOL(UIView *v) { return v.superview == bar.superview; });
        UIView *cancelLens = SGRGlassCapsuleInside(cancel, &kCancelGlassKey,
                                  CGSizeMake(cancel.bounds.size.width + 2 * kCancelPadding, box.bounds.size.height), NO);
        SGRDarkenGlass(cancelLens, &kCancelDimKey, box.bounds.size.height / 2, SGRBarDim);
    }
    static BOOL logged;
    if (!logged && bar.window) {
        logged = YES;
        SGLog(@"redesign playlist: find-on-page search bar %@ in glass", NSStringFromCGRect(bar.bounds));
    }
}
%end

static char kDockKey, kNavigationAlphaKey, kSearchLeavingKey;

SGRSearchDock *SGRPlaylistSearchDock(UIViewController *controller) {
    return objc_getAssociatedObject(controller, &kDockKey);
}

static void dockPlaylistField(UIViewController *controller) {
    if (objc_getAssociatedObject(controller, &kDockKey) ||
        [objc_getAssociatedObject(controller, &kSearchLeavingKey) boolValue]) return;
    UINavigationController *stack = controller.navigationController;
    UINavigationBar *navigation = stack.navigationBar;
    UIView *title = controller.navigationItem.titleView;
    UIView *source = SGRFindByIdentifier(title, @"PL.SearchViewController.SearchBar", NULL);
    if (!source) source = SGRFindByIdentifier(navigation, @"PL.SearchViewController.SearchBar", NULL);
    UISearchBar *bar = [source isKindOfClass:UISearchBar.class] ? (UISearchBar *)source : nil;
    UITextField *field = bar.searchTextField;
    if ([source isKindOfClass:UITextField.class]) field = (UITextField *)source;
    if (!field.window || field.window != controller.viewIfLoaded.window) return;
    UIBarButtonItem *cancel = controller.navigationItem.rightBarButtonItem ?: navigation.topItem.rightBarButtonItem;
    BOOL canCancelBar = [bar.delegate respondsToSelector:@selector(searchBarCancelButtonClicked:)];
    if (!cancel.action && !canCancelBar && stack.topViewController != controller) return;
    __weak UIViewController *weakController = controller;
    __weak UIBarButtonItem *nativeCancel = cancel;
    __weak UISearchBar *nativeBar = bar;
    UIWindow *window = field.window;
    UIView *preview = SGRPlaylistPendingPullPreview(window);
    SGRSearchDock *dock = [SGRSearchDock showField:field close:^{
        UIBarButtonItem *item = nativeCancel;
        if (item.action && [UIApplication.sharedApplication sendAction:item.action to:item.target from:item forEvent:nil]) return;
        UISearchBar *searchBar = nativeBar;
        if ([searchBar.delegate respondsToSelector:@selector(searchBarCancelButtonClicked:)]) {
            [searchBar.delegate searchBarCancelButtonClicked:searchBar];
            return;
        }
        UIViewController *page = weakController;
        UINavigationController *nav = page.navigationController;
        if (page && nav.topViewController == page) [nav popViewControllerAnimated:YES];
    } fromPreview:preview];
    if (!dock) return;
    SGRPlaylistConsumePullPreview(window, preview);
    objc_setAssociatedObject(controller, &kDockKey, dock, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(controller, &kNavigationAlphaKey, @(navigation.alpha), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    navigation.alpha = 0;
    [controller.viewIfLoaded setNeedsLayout];
}

%group SGRPlaylistFindDock
%hook _TtC35ListUXPlatform_FreeTierPlaylistImpl23FTPSearchViewController
- (void)viewWillAppear:(BOOL)animated {
    objc_setAssociatedObject(self, &kSearchLeavingKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    %orig;
}
- (void)viewDidLayoutSubviews {
    %orig;
    dockPlaylistField((UIViewController *)self);
}
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    dockPlaylistField((UIViewController *)self);
}
- (void)viewWillDisappear:(BOOL)animated {
    UIViewController *controller = (UIViewController *)self;
    objc_setAssociatedObject(self, &kSearchLeavingKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    SGRSearchDock *dock = objc_getAssociatedObject(self, &kDockKey);
    if (dock) {
        [dock restoreField];
        objc_setAssociatedObject(self, &kDockKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        NSNumber *alpha = objc_getAssociatedObject(self, &kNavigationAlphaKey);
        controller.navigationController.navigationBar.alpha = alpha.doubleValue;
    }
    %orig;
}
%end
%end

%ctor {
    if (!SGRedesignedUI()) return;
    if (!SGBelowiOS26()) return;
    %init;
    Class search = SGRSwiftClass(@"ListUXPlatform_FreeTierPlaylistImpl", @"FTPSearchViewController");
    if (search) %init(SGRPlaylistFindDock, _TtC35ListUXPlatform_FreeTierPlaylistImpl23FTPSearchViewController = search);
    SGRequireClasses(@[@"SPTSearchBar"]);
}
