#import <objc/message.h>
#import <objc/runtime.h>
#import "Core/SGCore.h"
#import "Core/SGGlass.h"
#import "Settings/SGModPage.h"
#import "Redesigned/Kit/SGRAccent.h"
#import "Redesigned/Kit/SGRAccentSwatches.h"
#import "Core/SGBackdropLuma.h"
#import "Redesigned/Kit/SGRGlass.h"
#import "Redesigned/Kit/SGRTokens.h"
#import "Redesigned/Theme/AppLook.h"
#import "TabBarColor.h"
#import "TabBarInk.h"

// A picked color used to be fully opaque. Keep the saved hue; its new default tint is deliberately subtle.
static const NSInteger kDefaultTintIntensity = 18;

BOOL SGRBarTintAvailable(void) {
    return !SGBelowiOS26() && !SGRLookNow();
}

NSInteger SGRBarTintIntensity(NSString *key) {
    return MAX(0, MIN(100, SGInt(key, kDefaultTintIntensity)));
}

static NSInteger colorRGB(NSString *key) {
    NSInteger stored = SGInt(key, SGRGlassColorNone);
    if (stored == SGRGlassColorAccent) stored = SGRAccentRGB();
    return stored < 0 || stored > 0xFFFFFF || !SGRBarTintAvailable() ? SGRGlassColorNone : stored;
}

void SGRMigrateMiniPlayerTint(void) {
    if (SGString(SGRKeyMiniPlayerColor)) return;
    NSInteger old = SGInt(SGRKeyTabBarColor, SGRGlassColorNone);
    NSInteger rgb = old == SGRGlassColorAccent ? SGRAccentRGB() : old;
    // Previously the mini player inherited the tab color only when white read on it.
    // Store the independent value even when neutral, so changing the tab color later never affects it.
    SGSetInt(SGRKeyMiniPlayerColor, rgb >= 0 && rgb <= 0xFFFFFF && !SGRBlackReadsBetter(rgb) ? old : SGRGlassColorNone);
}

static UIColor *tint(NSInteger rgb, NSInteger percent) {
    if (rgb < 0 || percent <= 0) return nil;
    // The panes ask during layout; a small fixed cache avoids allocating a new UIColor on every pass.
    static NSInteger values[4], strengths[4];
    static UIColor *colors[4];
    static NSUInteger next;
    for (NSUInteger i = 0; i < 4; i++)
        if (colors[i] && values[i] == rgb && strengths[i] == percent) return colors[i];
    NSUInteger slot = next++ % 4;
    values[slot] = rgb; strengths[slot] = percent;
    return colors[slot] = [SGColorRGB(rgb) colorWithAlphaComponent:percent / 100.0];
}

// The actual ink contrast uses the tinted surface, not the fully opaque hue at 1%.
// A conservative dark glass base is used for the resting bar; the glass appearance retains dark mode at low intensity.
static NSInteger compositedRGB(NSInteger rgb, NSInteger percent) {
    NSInteger result = 0;
    for (NSInteger shift = 0; shift <= 16; shift += 8) {
        NSInteger channel = lround(((rgb >> shift) & 255) * percent / 100.0 + 32 * (100 - percent) / 100.0);
        result |= channel << shift;
    }
    return result;
}

UIColor *SGRTabBarColor(void) {
    return tint(colorRGB(SGRKeyTabBarColor), SGRBarTintIntensity(SGRKeyTabBarTintIntensity));
}

UIColor *SGRTabBarInk(void) {
    NSInteger rgb = colorRGB(SGRKeyTabBarColor), percent = SGRBarTintIntensity(SGRKeyTabBarTintIntensity);
    if (rgb < 0 || !percent) return nil;
    return SGRBlackReadsBetter(compositedRGB(rgb, percent)) ? UIColor.blackColor : UIColor.whiteColor;
}

// Search fields and other chrome keep following the tab-bar color, not the independently styled mini player.
UIColor *SGRBarColor(void) {
    NSInteger rgb = colorRGB(SGRKeyTabBarColor), percent = SGRBarTintIntensity(SGRKeyTabBarTintIntensity);
    if (rgb < 0 || !percent || SGRBlackReadsBetter(compositedRGB(rgb, percent))) return nil;
    return tint(SGRDarkEnough(rgb), percent);
}

NSNotificationName const SGRMiniPlayerTrackTintDidChangeNotification = @"spotifyglass.redesign.miniPlayerTrackTintDidChange";
static UIColor *sg_miniTrackColor;

void SGRSetMiniPlayerTrackTint(UIColor *color) {
    if (color == sg_miniTrackColor || [color isEqual:sg_miniTrackColor]) return;
    sg_miniTrackColor = color;
    [NSNotificationCenter.defaultCenter postNotificationName:SGRMiniPlayerTrackTintDidChangeNotification object:nil];
}

BOOL SGRMiniPlayerFollowsTrackColor(void) {
    return SGHidden(SGRKeyMiniPlayerFollowTrackColor);
}

UIColor *SGRMiniPlayerColor(void) {
    if (!SGRBarTintAvailable()) return nil;
    if (SGRMiniPlayerFollowsTrackColor()) {
        // This is the original mini-player card's color already supplied by the app. No artwork analysis or
        // request is made. Until that card supplies a color, use neutral glass rather than the previous track.
        CGFloat r, g, b, a;
        if (![sg_miniTrackColor getRed:&r green:&g blue:&b alpha:&a] || a <= 0.01) return nil;
        NSInteger rgb = ((NSInteger)lround(MIN(1, MAX(0, r)) * 255) << 16)
                      | ((NSInteger)lround(MIN(1, MAX(0, g)) * 255) << 8)
                      | (NSInteger)lround(MIN(1, MAX(0, b)) * 255);
        return tint(SGRDarkEnough(rgb), SGRBarTintIntensity(SGRKeyMiniPlayerTrackTintIntensity));
    }
    NSInteger rgb = colorRGB(SGRKeyMiniPlayerColor);
    return rgb < 0 ? nil : tint(SGRDarkEnough(rgb), SGRBarTintIntensity(SGRKeyMiniPlayerTintIntensity));
}

UIUserInterfaceStyle SGRTabBarStyle(void) {
    return SGRTabBarInk() == UIColor.blackColor ? UIUserInterfaceStyleLight : UIUserInterfaceStyleDark;
}

void SGRInkTabBar(UITabBar *bar) {
    UIColor *ink = SGRTabBarInk();
    bar.tintColor = ink ?: SGRAccent();
    UIUserInterfaceStyle style = SGRTabBarStyle();
    if (bar.overrideUserInterfaceStyle != style) bar.overrideUserInterfaceStyle = style;
}

UIColor *SGRBarTint(void) {
    static UIColor *tint;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        if (!SGBelowiOS26() && !SGRLookNow()) tint = SGGlassDimmedTint();
    });
    return tint;
}

static BOOL dims(void) {
    return SGRBarTint() && SGEnabled(SGRKeyBarDim);
}

static BOOL translucentTint(UIColor *color) {
    return !color || CGColorGetAlpha(color.CGColor) < 0.999;
}

BOOL SGRBarDims(void) {
    return dims() && translucentTint(SGRBarColor());
}

BOOL SGRMiniPlayerDims(void) {
    return dims() && translucentTint(SGRMiniPlayerColor());
}

// Keep the neutral bright-backdrop dimming underneath a translucent user tint. A 1% hue must not
// switch off the contrast protection that uncolored glass had before.
static UIColor *overDim(UIColor *color, UIColor *dim) {
    if (!color) return dim;
    if (!dim) return color;
    CGFloat r,g,b,a,dr,dg,db,da;
    if (![color getRed:&r green:&g blue:&b alpha:&a] || ![dim getRed:&dr green:&dg blue:&db alpha:&da]) return color;
    CGFloat alpha = a + da*(1-a);
    if (alpha <= 0) return nil;
    return [UIColor colorWithRed:(r*a+dr*da*(1-a))/alpha green:(g*a+dg*da*(1-a))/alpha
                            blue:(b*a+db*da*(1-a))/alpha alpha:alpha];
}

static void tintBarGlass(UIView *pane, BOOL miniPlayer) {
    static char kTintedKey;
    // A pane switched off (SGRShowGlass) has no effect to change, and is looked at again once it shows.
    if (!SGRBarTintAvailable() || ![pane isKindOfClass:UIVisualEffectView.class]) return;
    UIColor *tint = miniPlayer ? SGRMiniPlayerColor() : SGRBarColor();
    BOOL follows = miniPlayer ? SGRMiniPlayerDims() : SGRBarDims();
    if (!follows) SGStopBehind(pane);
    else if (SGBrightBehind(pane, ^(UIView *view) { tintBarGlass(view, miniPlayer); })) tint = overDim(tint, SGRBarTint());
    UIVisualEffectView *glass = (UIVisualEffectView *)pane;
    UIColor *was = objc_getAssociatedObject(pane, &kTintedKey);
    if (!glass.effect || tint == was || [tint isEqual:was]) return;
    objc_setAssociatedObject(pane, &kTintedKey, tint, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    UIVisualEffect *effect = SGGlassEffect();
    if (tint) [effect setValue:tint forKey:@"tintColor"];
    [UIView animateWithDuration:pane.window ? 0.25 : 0 animations:^{ glass.effect = effect; }];
}

void SGRTintBarGlass(UIView *pane) { tintBarGlass(pane, NO); }
void SGRTintMiniPlayerGlass(UIView *pane) { tintBarGlass(pane, YES); }

void (^SGRPlatterTinted)(void);

UIColor *SGRTabBarGlassTint(UIView *platter) {
    UIColor *picked = SGRTabBarColor();
    BOOL follows = dims() && translucentTint(picked) && SGRTabBarInk() != UIColor.blackColor;
    if (!follows && platter) SGStopBehind(platter);
    if (!follows) return picked;
    static UIColor *dark;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ dark = [UIColor colorWithWhite:0 alpha:SGRBarDim]; });
    return SGBrightBehind(platter, ^(UIView *view) {
        SGRTintTabBarPlatter(view);
        if (SGRPlatterTinted) SGRPlatterTinted();
    }) ? overDim(picked, dark) : picked;
}

UIView *SGRTabBarPlatter(UIView *bar) {
    if (!bar) return nil;
    return SGFirstView(bar, ^BOOL(UIView *v) {
        return !v.hidden && v.alpha >= 0.01 && SGClassNamed(v.class, @"PlatterView");
    });
}

void SGRTintTabBarPlatter(UIView *platter) {
    static char kTintKey;
    if (!platter) return;
    UIColor *color = SGRTabBarGlassTint(platter);
    if ((!color && !objc_getAssociatedObject(platter, &kTintKey))) return;
    // -[UIView _background] is the _UIViewGlass UIKit draws the platter with (UIKitCore, iOS 27.0).
    SEL get = NSSelectorFromString(@"_background"), set = NSSelectorFromString(@"_setBackground:");
    id glass = [platter respondsToSelector:get] ? ((id (*)(id, SEL))objc_msgSend)(platter, get) : nil;
    if (![glass respondsToSelector:@selector(setTintColor:)] || ![platter respondsToSelector:set]) {
        static dispatch_once_t once;
        dispatch_once(&once, ^{ SGLog(@"tab bar: no glass to tint on %@ (%@)", platter.class, [glass class]); });
        return;
    }
    UIColor *now = ((UIColor *(*)(id, SEL))objc_msgSend)(glass, @selector(tintColor));
    if (now == color || [now isEqual:color]) return;
    ((void (*)(id, SEL, id))objc_msgSend)(glass, @selector(setTintColor:), color);
    ((void (*)(id, SEL, id))objc_msgSend)(platter, set, glass);
    objc_setAssociatedObject(platter, &kTintKey, color, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
