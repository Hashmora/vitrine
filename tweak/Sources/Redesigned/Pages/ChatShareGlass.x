// Sharing through Messages uses its own modal SPNavigationController, not a
// NavigationUI sheet. Reuse the queue's material on that sheet, then dress
// the searchable field and actions without changing their event targets.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Pages.h"

static char kShareSearch, kShareRow, kShareInvite, kGroupName, kCancel, kSelfRecipient;
static char kMoreAction, kCopyAction, kSearchAction;
static char kSelfAvatarGlass, kSelfAvatarTransform, kLegacyShareMaterial;
static Class chatShareClass;
static char kShareInnerPrepared, kShareOuterPrepared, kChatPresentation, kChatStage;
static __weak UIWindow *pendingChatWindow;
static CFTimeInterval pendingChatUntil;
static NSHashTable<UITouch *> *chatOpeningTouches;

// The destination's controller does not exist when the initial page loader
// is presented. Identify New message or its Create group action before native dispatch,
// and bind that one opening to the UIKit presentation (never all page sheets).
// No extra recognizer, navigation request or artificial loading delay.
static BOOL isCreateGroupSource(UIView *view) {
    BOOL row = NO;
    for (UIView *v = view; v && ![v isKindOfClass:UIWindow.class]; v = v.superview) {
        if ([v.accessibilityIdentifier isEqualToString:@"CreateGroup.Row"]) row = YES;
        if (row && SGClassNamed(v.class, @"Campfire_SharePageImpl") &&
            SGClassNamed(v.class, @"CreateGroupElement")) return YES;
        if ([v isKindOfClass:UIScrollView.class]) break;
    }
    return NO;
}

static BOOL isChatOpeningSource(UIView *view) {
    if (isCreateGroupSource(view)) return YES;
    BOOL named = NO;
    for (UIView *v = view; v && ![v isKindOfClass:UIWindow.class]; v = v.superview) {
        if ([v.accessibilityIdentifier isEqualToString:@"Components.UI.ChatNewMessageRow"] ||
            SGClassNamed(v.class, @"RedesignedHeaderNewMessageElement")) return YES;
        if ([v.accessibilityLabel isEqualToString:@"New message"]) named = YES;
        if (named && (SGClassNamed(v.class, @"Campfire_RecentChatsPageImpl") ||
                      SGClassNamed(v.class, @"Campfire_RecentsImpl"))) return YES;
        if ([v isKindOfClass:UIScrollView.class]) break;
    }
    return NO;
}

static BOOL isChatOpeningTouch(UITouch *touch) {
    UIView *view = touch.view;
    if (!view) return NO;
    if (isChatOpeningSource(view)) return YES;
    BOOL inDrawerOrMessages = NO;
    for (UIView *v = view; v && ![v isKindOfClass:UIWindow.class]; v = v.superview) {
        if (objc_getAssociatedObject(v, &kLegacyShareMaterial) ||
            [v.accessibilityIdentifier isEqualToString:@"SideDrawerView"] ||
            SGClassNamed(v.class, @"Campfire_RecentChatsPageImpl") ||
            SGClassNamed(v.class, @"Campfire_RecentsImpl")) { inDrawerOrMessages = YES; break; }
    }
    if (!inDrawerOrMessages) return NO;
    // Encore can assign the touch to the cell's backing rather than the
    // ListRow itself. Search just that small hit area, not the entire drawer.
    for (UIView *v = view; v && v.bounds.size.height <= 90 &&
         ![v isKindOfClass:UIScrollView.class]; v = v.superview) {
        UIView *source = SGFirstView(v, ^BOOL(UIView *sub) {
            return ([sub.accessibilityIdentifier isEqualToString:@"Components.UI.ChatNewMessageRow"] ||
                    isCreateGroupSource(sub)) &&
                !sub.hidden && sub.alpha > 0.01 && CGRectContainsPoint(sub.bounds, [touch locationInView:sub]);
        });
        if (source) return YES;
        if ([v isKindOfClass:UICollectionViewCell.class]) break;
    }
    return NO;
}

static void expectChatPresentation(UIWindow *window) {
    if (!window) return;
    pendingChatWindow = window;
    pendingChatUntil = CACurrentMediaTime() + 1.5;
}


// These actions are not all in the same Encore hierarchy: some are icon
// buttons, and others are tappable ListRow backings. Select the actual hit
// control, not the text label, so the material and press animation follow it.
static UIView *actionWithText(UIView *label, UIView *root) {
    UIView *fallback = nil;
    for (UIView *v = label; v && v != root; v = v.superview) {
        if (v.bounds.size.width < 28 || v.bounds.size.height < 26 ||
            v.bounds.size.height > 78 || v.bounds.size.width > root.bounds.size.width) continue;
        NSString *type = NSStringFromClass(v.class);
        BOOL hit = [v isKindOfClass:UIControl.class] ||
            [type containsString:@"Interactable"] || [type containsString:@"BackingButton"] ||
            [type containsString:@"Button"] || [type containsString:@"ListRow"] ||
            [v.accessibilityIdentifier hasSuffix:@".Row"];
        if (hit) return v;
        if (!fallback && (v.gestureRecognizers.count > 0 ||
                          (v.isAccessibilityElement && (v.accessibilityTraits & UIAccessibilityTraitButton))))
            fallback = v;
    }
    return fallback;
}

static void glassNamedActions(UIView *root) {
    if (!root) return;
    NSMutableSet<NSValue *> *seen = [NSMutableSet set];
    SGForEachView(root, ^(UIView *view) {
        NSString *name = nil;
        if ([view isKindOfClass:UILabel.class]) name = ((UILabel *)view).text;
        if (!name.length) name = view.accessibilityLabel;
        if (!name.length) return;
        NSString *lower = [name.lowercaseString stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        const void *key = NULL;
        if ([lower containsString:@"copy link"] || [lower isEqualToString:@"copy invite link"])
            key = &kCopyAction;
        else if ([lower isEqualToString:@"more"] || [lower hasPrefix:@"more options"])
            key = &kMoreAction;
        else if ([lower isEqualToString:@"search"] || [lower hasPrefix:@"search people"] ||
                 [lower hasPrefix:@"search for people"])
            key = &kSearchAction;
        if (!key) return;
        UIView *button = actionWithText(view, root);
        if (!button) return;
        NSValue *identity = [NSValue valueWithNonretainedObject:button];
        if ([seen containsObject:identity]) return;
        [seen addObject:identity];
        UIView *glass = SGRGlassFlatBox(button, key, NO);
        if (!glass) return;
        // Do not leave Encore's 100% opaque backing over the new glass.
        if (button.layer.backgroundColor && CGColorGetAlpha(button.layer.backgroundColor) > 0.15)
            button.layer.backgroundColor = NULL;
        if (button.backgroundColor && CGColorGetAlpha(button.backgroundColor.CGColor) > 0.15)
            button.backgroundColor = UIColor.clearColor;
        SGRUnclipUpTo(button, ^BOOL(UIView *ancestor) {
            return [ancestor isKindOfClass:UICollectionView.class] || ancestor == root;
        });
    });
}

// New message has a 48pt icon and a separate 402pt hit-test row for
// Create group and the signed-in user. The row is not meant to be glass:
// earlier named-action matching glassed the full 402pt button (and sometimes
// its outer ElementContentView). Keep only the icon/FaceStackView glass.
// Clean old backing views on reused cells without touching the native button,
// other list rows, or their actions.
static void removeWideGlassFromShareRow(UIView *row) {
    if (!row || row.bounds.size.width < 280) return;
    UIView *owner = row;
    for (NSUInteger depth = 0; owner && depth < 3; ++depth, owner = owner.superview) {
        NSArray<UIView *> *children = [owner.subviews copy];
        for (UIView *child in children) {
            NSString *type = NSStringFromClass(child.class);
            if (![type hasSuffix:@"LegacyGlassView"] &&
                ![type hasSuffix:@"SGGlassView"] &&
                ![type isEqualToString:@"SGLegacyGlassView"]) continue;
            if (child.bounds.size.width < 280 ||
                fabs(child.bounds.size.width - row.bounds.size.width) > 3) continue;
            [child removeFromSuperview];
        }
        if ([owner isKindOfClass:UICollectionViewCell.class]) break;
    }
}

static void glassAction(UIView *row, const void *key) {
    if (!row) return;
    __block UIView *box = nil;
    SGForEachView(row, ^(UIView *v) {
        if (![v isMemberOfClass:UIView.class] || fabs(v.bounds.size.width - 48) > 2 ||
            fabs(v.bounds.size.height - 48) > 2) return;
        __block BOOL icon = NO;
        SGForEachView(v, ^(UIView *child) {
            if (SGClassNamed(child.class, @"SPTEncoreIconView") ||
                [child isKindOfClass:UIImageView.class]) icon = YES;
        });
        if (icon) box = v; // closest 48pt plate to the real glyph
    });
    // Do not dress the full-width InviteLink.Row as a 390pt glass capsule.
    // Its only intended lens is the 48pt icon; a row laid out before the
    // icon exists must simply be handled by a later pass.
    if (!box) return;
    SGRGlassFlatBox(box, key, NO);
    box.backgroundColor = UIColor.clearColor;
    box.layer.backgroundColor = NULL;
    SGRHoldClear(box);
    SGRUnclipUpTo(box, ^BOOL(UIView *v) { return [v isKindOfClass:UICollectionView.class]; });
}

// A User.Row.Chat elsewhere (for example a different Campfire screen) must
// not inherit the share sheet's material when the common row class lays out.
static BOOL isShareRecipientRow(UIView *row) {
    if (![row.accessibilityIdentifier isEqualToString:@"User.Row.Chat"]) return NO;
    for (UIView *v = row.superview; v; v = v.superview) {
        if (SGClassNamed(v.class, @"Campfire_SharePageImpl") &&
            SGClassNamed(v.class, @"ChatRowShareSheet")) return YES;
        if ([v isKindOfClass:UICollectionViewCell.class]) break;
    }
    return NO;
}

// The self row has a 48pt FaceStackView containing its own AvatarView.
// Keep the real image/initials, inset only that content so the same 48pt
// material as Create group remains visible around it. Do not glass the row.
static void dressSelfAvatar(UIView *stack) {
    if (!SGUseLegacyGlass() || !stack) return;
    UIView *row = nil;
    for (UIView *v = stack.superview; v; v = v.superview) {
        if ([v.accessibilityIdentifier isEqualToString:@"User.Row.Chat"]) { row = v; break; }
        if ([v isKindOfClass:UICollectionViewCell.class]) break;
    }
    BOOL own = isShareRecipientRow(row) && [row.accessibilityLabel containsString:@"(you)"] &&
        fabs(stack.bounds.size.width - 48) <= 2 && fabs(stack.bounds.size.height - 48) <= 2;
    UIView *avatar = nil;
    NSUInteger count = 0;
    for (UIView *sub in stack.subviews) {
        if (!SGClassEndsWith(sub.class, @"AvatarView")) continue;
        avatar = sub; count++;
    }
    own = own && count == 1;
    UIView *old = objc_getAssociatedObject(stack, &kSelfAvatarGlass);
    if (!own) {
        [old removeFromSuperview];
        if (old) objc_setAssociatedObject(stack, &kSelfAvatarGlass, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    for (UIView *sub in stack.subviews) {
        NSValue *saved = objc_getAssociatedObject(sub, &kSelfAvatarTransform);
        if (!saved) continue;
        if (own && sub == avatar) continue;
        sub.layer.sublayerTransform = saved.CATransform3DValue;
        objc_setAssociatedObject(sub, &kSelfAvatarTransform, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (!own) return;
    UIView *glass = SGRGlassCapsuleInside(stack, &kSelfAvatarGlass, stack.bounds.size, NO);
    glass.accessibilityIdentifier = @"Vitrine.ChatShare.SelfAvatarGlass";
    // Scale the avatar's drawing, not its frame or its hit target. Its native
    // background layer and photo stay together, and cell layout stays 48pt.
    NSValue *saved = objc_getAssociatedObject(avatar, &kSelfAvatarTransform);
    if (!saved) {
        saved = [NSValue valueWithCATransform3D:avatar.layer.sublayerTransform];
        objc_setAssociatedObject(avatar, &kSelfAvatarTransform, saved, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    CATransform3D inset = CATransform3DScale(saved.CATransform3DValue, 2.0/3.0, 2.0/3.0, 1);
    if (!CATransform3DEqualToTransform(avatar.layer.sublayerTransform, inset)) {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        avatar.layer.sublayerTransform = inset;
        [CATransaction commit];
    }
}

static void dressSelfRow(UIView *row) {
    if (!SGUseLegacyGlass() || !isShareRecipientRow(row)) return;
    UIView *old = objc_getAssociatedObject(row, &kSelfRecipient);
    [old removeFromSuperview];
    if (old) objc_setAssociatedObject(row, &kSelfRecipient, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if ([row.accessibilityLabel containsString:@"(you)"]) removeWideGlassFromShareRow(row);
    SGForEachView(row, ^(UIView *v) {
        if (SGClassEndsWith(v.class, @"FaceStackView")) dressSelfAvatar(v);
    });
}

// The actual presented controller is the MusicAppPageHosting ancestor, not
// the nested SPNavigationController. Scope early preparation to that UIKit
// page-sheet so the drawer and main window never lose their background.
static UIPresentationController *sharePresentation(UIViewController *c) {
    for (UIViewController *v = c; v; v = v.parentViewController) {
        if (!v.presentingViewController && !v.isBeingPresented) continue;
        UIPresentationController *pc = v.presentationController;
        if (pc.presentedViewController == v &&
            [NSStringFromClass(pc.class) isEqualToString:@"_UIPageSheetPresentationController"]) return pc;
    }
    return nil;
}

static UIView *nativeSharePane(UIView *root, UIPresentationController *pc) {
    if (!pc) return SGRSheetPaneOf(root);
    UIView *presented = pc.presentedViewController.viewIfLoaded;
    UIView *container = pc.containerView;
    if (!presented || !container || (root != presented && ![root isDescendantOfView:presented])) return nil;
    // The wrapper exists before root.window is set. Use the actual presentation
    // container as the boundary, not the window or a guessed sheet height.
    for (UIView *v = presented; v && v != container; v = v.superview) {
        if (![v isDescendantOfView:container]) break;
        if (![NSStringFromClass(v.superview.class) isEqualToString:@"UIDropShadowView"]) continue;
        if (v.bounds.size.width > 1 && v.bounds.size.height > 1) return v;
    }
    return nil;
}

static void holdShareBacking(UIView *view) {
    if (!view) return;
    SGRHoldClear(view);
    if (view.backgroundColor && ![view.backgroundColor isEqual:UIColor.clearColor]) view.backgroundColor = UIColor.clearColor;
    if (view.layer.backgroundColor) view.layer.backgroundColor = NULL;
    if (view.opaque) view.opaque = NO;
    if (view.layer.opaque) view.layer.opaque = NO;
}

static void clearNativeShareSurfaces(UIView *view, UIView *pane, NSUInteger depth) {
    if (!view || depth > 12 || [view isKindOfClass:SGLegacyGlassView.class] ||
        [view isKindOfClass:UIVisualEffectView.class]) return;
    if (view.bounds.size.width < pane.bounds.size.width - 2) return;
    BOOL surface = SGRIsSheetSurface(view.layer.backgroundColor) || SGRIsSheetSurface(view.backgroundColor.CGColor);
    if (surface) {
        view.backgroundColor = UIColor.clearColor; view.layer.backgroundColor = NULL;
        SGRHoldClear(view);
    }
    if (view.opaque) { view.opaque = NO; view.layer.opaque = NO; }
    if ([view isKindOfClass:UIScrollView.class]) {
        // The full-width list can receive its native grey after viewDidLoad.
        holdShareBacking(view);
        return;
    }
    for (UIView *sub in view.subviews) clearNativeShareSurfaces(sub, pane, depth+1);
}

// Save in attaches the material to the sheet container while its loader is
// still present. New message uses a different UIKit wrapper but follows the
// same ownership rule: one glass pane, independent of the content's lifetime.
static void prepareLegacyShareHost(UIPresentationController *pc, UIViewController *chat, BOOL force) {
    if (!SGUseLegacyGlass() || !pc) return;
    UIViewController *host = pc.presentedViewController;
    UIView *presented = host.viewIfLoaded;
    if (!presented) return;
    UIView *root = chat.viewIfLoaded;
    UIView *outer = nativeSharePane(presented, pc);
    UIView *glass = outer ? objc_getAssociatedObject(outer, &kLegacyShareMaterial) : nil;
    NSNumber *stage = objc_getAssociatedObject(host, &kChatStage);
    NSInteger nextStage = root ? 2 : 1;
    BOOL sameStage = stage.integerValue == nextStage;
    // UIKit can lay out the presenting sheet while its child animates. Each
    // presentation owns a material; only the front sheet owns the global paint
    // watcher. Never let a background sheet repeatedly claim that watcher.
    UIViewController *childSheet = host.presentedViewController;
    UIPresentationController *childPC = childSheet.presentationController;
    BOOL coveredByChat = childPC && childPC != pc &&
        [objc_getAssociatedObject(childPC, &kChatPresentation) boolValue] &&
        !childSheet.isBeingDismissed;
    BOOL ownsPaint = !coveredByChat;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    holdShareBacking(presented);
    // These are the template/loader roots, not the spinner glyph itself.
    // Clear them even before they receive their final dimensions.
    for (UIViewController *child in host.childViewControllers) {
        if (!SGClassNamed(child.class, @"LoadableTemplateViewController")) continue;
        holdShareBacking(child.viewIfLoaded);
        for (UIViewController *loader in child.childViewControllers) {
            if (SGClassNamed(loader.class, @"SpinnerLoadingView")) holdShareBacking(loader.viewIfLoaded);
        }
    }
    if (root) holdShareBacking(root);
    // The loader and shadow wrapper may receive their opaque backing before
    // the template has nonzero bounds. Hold their structural paint now.
    if (!sameStage || force || nextStage == 1) {
        UIView *loaderView = SGFirstView(presented, ^BOOL(UIView *v) {
            return [v.accessibilityIdentifier isEqualToString:@"PageLoader.LoadingView"];
        });
        holdShareBacking(loaderView);
    }
    if (outer && [NSStringFromClass(outer.superview.class) isEqualToString:@"UIDropShadowView"])
        holdShareBacking(outer.superview);
    UIView *boundary = outer ?: presented;
    UIView *spine = root ?: presented;
    if (spine == boundary || [spine isDescendantOfView:boundary]) {
        for (UIView *v = spine; v; v = v.superview) {
            holdShareBacking(v);
            if (v == boundary) break;
        }
    }
    // Even on an otherwise unchanged layout a new spinner can have joined
    // the host. Clear the structural roots above first, then skip the sweep.
    if (!force && sameStage && glass && glass.superview == outer &&
        (coveredByChat || sgr_sheetChromeRoot == outer) && CGRectEqualToRect(glass.frame, outer.bounds)) {
        [CATransaction commit];
        return;
    }
    if (presented.bounds.size.width > 1) clearNativeShareSurfaces(presented, presented, 0);
    if (outer) {
        UIView *pane = chat.navigationController.presentationController.presentedView;
        if (!pane) pane = chat.navigationController.view.superview;
        if (pane && pane != outer && [pane isDescendantOfView:outer] && !objc_getAssociatedObject(pane, &kShareInnerPrepared)) {
            SGRRemoveSheetGlass(pane);
            objc_setAssociatedObject(pane, &kShareInnerPrepared, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            holdShareBacking(pane);
        }
        if (!glass || glass.superview != outer || (ownsPaint && sgr_sheetChromeRoot != outer) ||
            !CGRectEqualToRect(glass.frame, outer.bounds)) {
            UIView *priorPaintRoot = sgr_sheetChromeRoot;
            glass = SGRGlassSheetView(outer);
            if (glass) objc_setAssociatedObject(outer, &kLegacyShareMaterial, glass, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            if (coveredByChat && priorPaintRoot && priorPaintRoot != outer)
                sgr_sheetChromeRoot = priorPaintRoot;
        }
        if (glass) {
            glass.accessibilityIdentifier = @"Vitrine.ChatShare.SheetMaterial";
            SGRDimSheetGlass(glass, 0.52);
            if (!sameStage) {
                objc_setAssociatedObject(host, &kChatStage, @(nextStage), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
#if SG_DRIVER
                SGLog(@"chat share: %@ stage material=%p pane=%p", nextStage == 1 ? @"loading" : @"content", (__bridge void *)glass, (__bridge void *)outer);
#endif
            }
        }
        if (!outer.clipsToBounds) outer.clipsToBounds = YES;
        clearNativeShareSurfaces(outer, outer, 0);
    }
    [CATransaction commit];
}

static void prepareLegacyShareSheet(UIViewController *c, UIPresentationController *pc) {
    if (!SGUseLegacyGlass()) return;
    UIView *root = c.viewIfLoaded;
    if (!root) return;
    // Before attachment there is no stable pane yet. Clear the page itself,
    // but do not create an inner temporary material that will be replaced.
    holdShareBacking(root);
    if (!pc) pc = sharePresentation(c);
    if (pc) {
        BOOL alreadyMarked = [objc_getAssociatedObject(pc, &kChatPresentation) boolValue];
        objc_setAssociatedObject(pc, &kChatPresentation, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        UIWindow *window = pc.containerView.window ?: pc.presentingViewController.viewIfLoaded.window;
        // A relayout of the parent must not consume the child opening token.
        if (!alreadyMarked && window && window == pendingChatWindow) { pendingChatWindow = nil; pendingChatUntil = 0; }
        prepareLegacyShareHost(pc, c, NO);
        return;
    }
    // Some share entry points use Spotify's own sheet rather than UIKit's
    // page sheet. Preserve that existing path and never glass a bare root.
    UIView *outer = SGRSheetPaneOf(root);
    if (!outer) return;
    for (UIView *v = root; v; v = v.superview) {
        holdShareBacking(v);
        if (v == outer) break;
    }
    UIView *pane = c.navigationController.presentationController.presentedView;
    if (!pane) pane = c.navigationController.view.superview;
    if (pane && pane != outer && [pane isDescendantOfView:outer] && !objc_getAssociatedObject(pane, &kShareInnerPrepared)) {
        SGRRemoveSheetGlass(pane);
        objc_setAssociatedObject(pane, &kShareInnerPrepared, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        holdShareBacking(pane);
    }
    UIView *glass = SGRGlassSheetView(outer);
    if (glass) SGRDimSheetGlass(glass, 0.52);
    clearNativeShareSurfaces(outer, outer, 0);
}

static void shareGlass(UIViewController *c) {
    UIView *root = c.viewIfLoaded;
    if (!root) return;
    UIView *pane = c.navigationController.presentationController.presentedView;
    if (!pane) pane = c.navigationController.view.superview;
    BOOL legacy = SGUseLegacyGlass();
    UIView *outer = SGRSheetPaneOf(root);
    if (legacy) {
        prepareLegacyShareSheet(c, nil);
        if (root.bounds.size.width > 1) clearNativeShareSurfaces(root, root, 0);
    } else if (!legacy && outer && pane && pane != outer) {
        // The sheet owns one glass pane. In Round 7 the inner navigation
        // container's glass was torn down on EVERY viewDidLayoutSubviews,
        // restoring its solid fill in between frames: light/dark flashing.
        // Strip it once, and keep that same container permanently clear.
        if (!objc_getAssociatedObject(pane, &kShareInnerPrepared)) {
            SGRRemoveSheetGlass(pane);
            objc_setAssociatedObject(pane, &kShareInnerPrepared, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        pane.backgroundColor = UIColor.clearColor;
        pane.layer.backgroundColor = NULL;
        SGRHoldClear(pane);
        if (!objc_getAssociatedObject(outer, &kShareOuterPrepared)) {
            UIView *glass = SGRGlassSheetChrome(outer);
            if (glass) SGRDimSheetGlass(glass, 0.52);
            objc_setAssociatedObject(outer, &kShareOuterPrepared, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
    // Never create a temporary glass pane on the navigation wrapper before
    // the actual NavigationUI sheet has been attached. The old fallback made
    // the first appearance alternate between the two material surfaces.
    // This modal owns an SPNavigationBar and a separate blurred backing strip;
    // hiding _UIBarBackground alone leaves that strip visible.
    UIView *blur = SGRBarBlurOf(c.navigationController);
    UINavigationBar *bar = c.navigationController.navigationBar;
    // In these shallow sheets the navigation row hugs the very top curve.
    // Move the WHOLE row (Cancel and centred heading together) below that
    // curve; never extend Cancel's glass beyond the sheet's upper corner.
    CGAffineTransform lower = CGAffineTransformMakeTranslation(0, 12);
    if (bar && !CGAffineTransformEqualToTransform(bar.transform, lower))
        bar.transform = lower;
    // In the modal's SPNavigationController the blur sometimes lives beside
    // the bar, deeper than the ordinary page-bar lookup searches.
    for (UIView *sibling in bar.superview.subviews) {
        if (![sibling isMemberOfClass:UIView.class] ||
            sibling.bounds.size.height < 44 || sibling.bounds.size.height > 100 ||
            fabs(sibling.bounds.size.width - bar.bounds.size.width) > 2) continue;
        for (UIView *inner in sibling.subviews) {
            if ([inner isKindOfClass:UIVisualEffectView.class]) {
                blur = sibling;
                break;
            }
        }
        if (blur == sibling) break;
    }
    if (blur) {
        if (!blur.layer.mask) blur.layer.mask = [CALayer layer];
        if (blur.alpha != 0) blur.alpha = 0;
        blur.userInteractionEnabled = NO;
    }
    UIView *opaqueBar = SGRChildNamed(bar, @"_UIBarBackground");
    if (opaqueBar && opaqueBar.alpha != 0) opaqueBar.alpha = 0;
    UIView *field = SGRFindByIdentifier(root, @"Components.ChatShareHeader.Private.SearchField", &kShareSearch);
    if (field && field.bounds.size.height > 1) {
        SGRGlassFillBox(field, &kShareSearch, YES);
        field.backgroundColor = UIColor.clearColor;
        field.layer.backgroundColor = NULL;
        SGRHoldClear(field);
        SGRUnclipUpTo(field, ^BOOL(UIView *v) { return v == root; });
    }
    // The second step inserts a Group name Encore field between Search and the
    // contacts list. Its rectangular grey backdrop becomes a search-like pill.
    UIView *groupName = SGRFindByIdentifier(root, @"Components.UI.ChatGroupInputSharePage", &kGroupName);
    if (groupName && groupName.bounds.size.height > 1) {
        SGRGlassFillBox(groupName, &kGroupName, YES);
        groupName.backgroundColor = UIColor.clearColor;
        groupName.layer.backgroundColor = NULL;
        SGRHoldClear(groupName);
        SGRUnclipUpTo(groupName, ^BOOL(UIView *v) { return v == root; });
        // The real EncoreTextField is a private mangled Swift subclass, not
        // named "EncoreTextField" exactly. Clear its inset background too.
        SGForEachView(groupName, ^(UIView *sub) {
            if (SGClassEndsWith(sub.class, @"EncoreTextField")) {
                sub.backgroundColor = UIColor.clearColor;
                sub.layer.backgroundColor = NULL;
                SGRHoldClear(sub);
            }
        });
        // Unlike the field, this is a 48pt solid band spanning the whole
        // modal. It otherwise shows as a dark rectangle behind the capsule.
        UIView *band = groupName.superview.superview;
        if ([band isMemberOfClass:UIView.class] &&
            fabs(band.bounds.size.width - root.bounds.size.width) < 2 &&
            band.bounds.size.height >= 40 && band.bounds.size.height <= 56) {
            band.backgroundColor = UIColor.clearColor;
            band.layer.backgroundColor = NULL;
            SGRHoldClear(band);
        }
    }
    glassAction(SGRFindByIdentifier(root, @"CreateGroup.Row", &kShareRow), &kShareRow);
    glassAction(SGRFindByIdentifier(root, @"InviteLink.Row", &kShareInvite), &kShareInvite);
    glassNamedActions(root);
    // All list rows stay unglassed; the self recipient gets only its avatar disc.
    UIView *create = SGRFindByIdentifier(root, @"CreateGroup.Row", &kShareRow);
    removeWideGlassFromShareRow(create);
    SGForEachView(root, ^(UIView *v) { dressSelfRow(v); });
    // In Add people the Cancel navigation action is an Encore tertiary text
    // button, not the standard UIKit back control.
    UIView *content = SGRChildNamed(bar, @"_UINavigationBarContentView");
    UIView *cancel = SGRBarStackButton(content, YES);
    if ([cancel.accessibilityLabel isEqualToString:@"Cancel"] && cancel.bounds.size.height > 1) {
        SGRUnclipUpTo(cancel, ^BOOL(UIView *v) { return v.superview == bar; });
        cancel.backgroundColor = UIColor.clearColor;
        cancel.layer.backgroundColor = NULL;
        SGRHoldClear(cancel);
        if (legacy) {
            UIView *old = objc_getAssociatedObject(cancel, &kCancel);
            [old removeFromSuperview];
            objc_setAssociatedObject(cancel, &kCancel, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        } else {
            UIView *glass = SGRGlassCapsuleInside(cancel, &kCancel,
                CGSizeMake(MAX(64, cancel.bounds.size.width + 16), 44), NO);
            if (glass) SGRGlassSetFilm(glass, YES, 22);
        }
    }
}

// The share actions are reused list cells. Dress their actual backing buttons on
// the first layout, not after the share controller eventually lays out again.
static void dressEarlyShareAction(UIView *view) {
    NSString *identifier = view.accessibilityIdentifier;
    if ([identifier isEqualToString:@"User.Row.Chat"])
        dressSelfRow(view);
    else if ([identifier isEqualToString:@"CreateGroup.Row"])
        glassAction(view, &kShareRow);
    else if ([identifier isEqualToString:@"InviteLink.Row"])
        glassAction(view, &kShareInvite);
    else if ([identifier containsString:@"ChatShare"] ||
             [identifier containsString:@"CopyLink"] || [identifier containsString:@"InviteLink"])
        glassNamedActions(view);
}

// UIKit owns the first frame; the page's viewDidLayoutSubviews can happen
// only after the presentation has begun. Prepare after UIKit creates/positions
// its wrapper, still in the same transaction, rather than a delayed retry.
static UIViewController *chatShareIn(UIViewController *c) {
    if (!c || !chatShareClass) return nil;
    if ([c isKindOfClass:chatShareClass]) return c;
    for (UIViewController *child in c.childViewControllers) {
        UIViewController *found = chatShareIn(child);
        if (found) return found;
    }
    return nil;
}

static BOOL isPendingChatHost(UIPresentationController *pc) {
    UIViewController *host = pc.presentedViewController;
    if (!pendingChatWindow || CACurrentMediaTime() > pendingChatUntil ||
        !SGClassNamed(host.class, @"MusicAppPageHostingViewController")) return NO;
    UIWindow *window = pc.containerView.window ?: pc.presentingViewController.viewIfLoaded.window;
    if (window != pendingChatWindow) return NO;
    // The only pre-content shape observed for this route is a page host
    // containing a LoadableTemplate, with no destination yet (or a spinner).
    for (UIViewController *child in host.childViewControllers) {
        if (!SGClassNamed(child.class, @"LoadableTemplateViewController")) return NO;
        for (UIViewController *loader in child.childViewControllers) {
            if (SGClassNamed(loader.class, @"SpinnerLoadingView")) continue;
            // UIKit may already have built the empty navigation stack, before
            // the actual ChatShare page is attached to it.
            if ([loader isKindOfClass:UINavigationController.class] && !loader.childViewControllers.count) continue;
            return NO;
        }
    }
    return YES;
}

static void preparePresentedChatShare(UIPresentationController *pc, BOOL force) {
    if (!SGUseLegacyGlass()) return;
    UIViewController *chat = chatShareIn(pc.presentedViewController);
    BOOL marked = [objc_getAssociatedObject(pc, &kChatPresentation) boolValue];
    if (!marked && (chat || isPendingChatHost(pc))) {
        objc_setAssociatedObject(pc, &kChatPresentation, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        pendingChatWindow = nil;
        pendingChatUntil = 0;
        marked = YES;
    }
    if (!marked) return;
    prepareLegacyShareHost(pc, chat, force);
}

// The host and the template are laid out independently from UIKit's wrapper,
// especially when the loading view is replaced by SPNavigationController.
static void prepareChatLoader(UIViewController *controller) {
    UIPresentationController *pc = sharePresentation(controller);
    if (pc && ([objc_getAssociatedObject(pc, &kChatPresentation) boolValue] ||
               (pendingChatWindow && CACurrentMediaTime() <= pendingChatUntil)))
        preparePresentedChatShare(pc, NO);
}

%group SGRLegacyChatShareSource
%hook UIApplication
- (void)sendEvent:(UIEvent *)event {
    if (event.type == UIEventTypeTouches) {
        for (UITouch *touch in event.allTouches) {
            if (touch.phase == UITouchPhaseBegan && isChatOpeningTouch(touch)) {
                if (!chatOpeningTouches) chatOpeningTouches = [NSHashTable weakObjectsHashTable];
                [chatOpeningTouches addObject:touch];
            } else if (touch.phase == UITouchPhaseEnded || touch.phase == UITouchPhaseCancelled) {
                if (touch.phase == UITouchPhaseEnded && [chatOpeningTouches containsObject:touch] && isChatOpeningTouch(touch))
                    expectChatPresentation(touch.window);
                [chatOpeningTouches removeObject:touch];
            }
        }
    }
    %orig;
}
%end
%hook UIControl
- (void)sendAction:(SEL)action to:(id)target forEvent:(UIEvent *)event {
    BOOL activation = !event;
    for (UITouch *touch in event.allTouches) if (touch.phase == UITouchPhaseEnded) { activation = YES; break; }
    if (activation && isChatOpeningSource((UIView *)self)) expectChatPresentation(((UIView *)self).window);
    %orig;
}
- (void)sendAction:(UIAction *)action {
    if (isChatOpeningSource((UIView *)self)) expectChatPresentation(((UIView *)self).window);
    %orig;
}
%end
%end

%group SGRLegacyChatShareOpening
%hook SGRChatShareOpeningPage
- (void)viewDidLoad {
    %orig;
    prepareLegacyShareSheet((UIViewController *)self, nil);
}
%end
%end

%group SGRLegacyChatSharePresentation
%hook SGRChatSharePresentationController
- (void)presentationTransitionWillBegin {
    preparePresentedChatShare((UIPresentationController *)self, YES);
    %orig;
    preparePresentedChatShare((UIPresentationController *)self, YES);
}
- (void)containerViewWillLayoutSubviews {
    preparePresentedChatShare((UIPresentationController *)self, NO);
    %orig;
    preparePresentedChatShare((UIPresentationController *)self, NO);
}
- (void)containerViewDidLayoutSubviews {
    %orig;
    preparePresentedChatShare((UIPresentationController *)self, NO);
}
%end
%end

%ctor {
    if (!SGRedesignedUI() || !SGBelowiOS26()) return;
    Class row = SGRSwiftClass(@"LegacyUI_ECMCoreKit", @"InteractableLayoutBackingButton");
    if (row) SGRPassView(row, ^(UIView *view) { dressEarlyShareAction(view); });
    chatShareClass = SGRSwiftClass(@"Campfire_SharePageImpl", @"ChatSharePageViewController");
    if (SGUseLegacyGlass() && chatShareClass) {
        Class stack = NSClassFromString(@"_TtCE14Encore_FaceKitO16EncoreFoundation6Encore13FaceStackView");
        if (stack) SGRPassView(stack, ^(UIView *view) { dressSelfAvatar(view); });
        %init(SGRLegacyChatShareOpening, SGRChatShareOpeningPage = chatShareClass);
        Class presentation = NSClassFromString(@"_UIPageSheetPresentationController");
        if (presentation) {
            %init(SGRLegacyChatShareSource);
            %init(SGRLegacyChatSharePresentation, SGRChatSharePresentationController = presentation);
            SGRPassSwiftController(@"Navigation_PageAPIIntegrationImpl", @"MusicAppPageHostingViewController", ^(UIViewController *c) { prepareChatLoader(c); });
            SGRPassSwiftController(@"Tome_PageTemplateImpl", @"LoadableTemplateViewController", ^(UIViewController *c) { prepareChatLoader(c); });
            SGRPassSwiftController(@"Tome_PageLoaderViewImpl", @"SpinnerLoadingView", ^(UIViewController *c) { prepareChatLoader(c); });
        }
    }
    SGRPassSwiftController(@"Campfire_SharePageImpl", @"ChatSharePageViewController", ^(UIViewController *c) { shareGlass(c); });
}
