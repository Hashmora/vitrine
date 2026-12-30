#import <Foundation/Foundation.h>
#import "Settings/SGModPage.h"
// Host services are unused: only ordinary local visibility settings are exercised.
NSString *const SGMotionChangedNotification = @"harness-motion-change";
NSArray<SGModSection *> *SGKnownFlags(NSArray<SGModSection *> *sections) { return sections; }
#import "Core/SGPrefs.h"
#import "Redesigned/NowPlayingBar/NowPlayingBar.h"
// Compact-phone environment fixture. The real provider reads the ordinary settings.
BOOL SGRBarSlim(UIWindow *window) { return !SGHidden(SGKeyStock); }
BOOL SGRIsBarCompact(UIWindow *window) { return SGFlag(SGRKeyBarCompact, SGRBarSlim(window)); }
BOOL SGRIsBarProgressEnabled(void) { return SGEnabled(SGRKeyBarProgress); }

#import "Redesigned/Theme/AppLook.h"
NSInteger SGRAccentRGB(void) { return 0x1ED760; }
UIColor *SGRAccent(void) { return [UIColor colorWithRed:0.12 green:0.84 blue:0.38 alpha:1]; }
SGRLook *SGRLookNow(void) { return nil; }
const CGFloat SGRBarDim = 0.45;
