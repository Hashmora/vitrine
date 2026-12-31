#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Home.h"
#import "Shared/SettingsPreview/ScreenPreview.h"
#import "Shared/PreviewArtwork/SGPreviewArtwork.h"
#import "Shared/Flags/Flags.h"

// Grayed out while the gradient is off, and set all the same: it can be made ready before it is turned on.
static SGModRow *choiceRow(NSString *title, SGHomeChoice choice) {
    SGModRow *row = SGPickRow(title, nil, SGHomeChoiceKey(choice), SGHomeChoiceNames(choice), SGHomeChoiceDefault(choice));
    row.dimsWithout = SGKeyHomeGradient;
    return row;
}

UIViewController *SGLibrarySettingsPage(void) {
    return [[SGModPage alloc] initWithTitle:@"Library" intro:nil sections:SGKnownFlags(@[
        SGNotedSection(nil, @[
            SGFlagRow(@"Denser rows", @"ios-feature-yourlibaryx.denser_rows_enabled"),
            SGFlagRow(@"Sort playlists by recently updated", @"ios-feature-yourlibaryx.recently_updated_playlists_sort_enabled"),
            SGFlagRow(@"Sort artists by recently updated", @"ios-feature-yourlibaryx.recently_updated_artists_sort_enabled"),
            SGFlagRow(@"Recents", @"ios-feature-yourlibaryx.recents_enabled"),
            SGFlagRow(@"Recents sort order", @"ios-feature-yourlibaryx.recents_sort_order_enabled"),
            SGFlagRow(@"Library settings", @"ios-feature-yourlibaryx.library_settings_enabled"),
            SGFlagRow(@"Library Pro", @"ios-feature-yourlibaryx.your_library_pro_enabled"),
        ], @"On forces this feature on. Off lets Spotify decide."),
    ]) footer:@"To move a pinned item in Your Library, hold it until it lifts, then drag right away. The order stays on this device."];
}

@interface SGHomePreviewWash : UIView
@end
@implementation SGHomePreviewWash
- (void)layoutSubviews { [super layoutSubviews]; CALayer *first = self.layer.sublayers.firstObject; if ([first isKindOfClass:CAGradientLayer.class]) first.frame = self.bounds; }
@end
static UIView *nativePreview(NSInteger context, NSArray<SGModRow *> *rows) {
    if (context == 0) {
        SGHomePreviewWash *wash = [SGHomePreviewWash new]; SGPreviewHeight(wash, 150);
        wash.accessibilityIdentifier = SGKeyHomeGradient; wash.clipsToBounds = YES; wash.layer.cornerRadius = 12;
        wash.backgroundColor = SGColorRGB(0x151518);
        if (SGPreviewShown(rows, SGKeyHomeGradient, NO)) {
            CAGradientLayer *gradient = [CAGradientLayer layer];
            UIColor *tint = SGColorRGB(SGHomeTint(SGHomeChoiceValue(SGHomeChoiceTint)));
            CGFloat factor[] = {0.65, 1, 1.65};
            CGFloat r,g,b,a; [tint getRed:&r green:&g blue:&b alpha:&a]; CGFloat f = factor[SGHomeChoiceValue(SGHomeChoiceStrength)];
            tint = [UIColor colorWithRed:MIN(1,r*f) green:MIN(1,g*f) blue:MIN(1,b*f) alpha:1];
            gradient.colors = @[(id)tint.CGColor,(id)wash.backgroundColor.CGColor]; gradient.endPoint = CGPointMake(0.5, (CGFloat[]){0.35,0.6,0.82,1}[SGHomeChoiceValue(SGHomeChoiceHeight)]);
            [wash.layer addSublayer:gradient];
        }
        UIStackView *tiles = SGPreviewStack(@[SGPreviewRealArt(48,SGPreviewStarboyArtwork),SGPreviewRealArt(48,SGPreviewAfterHoursArtwork),SGPreviewRealArt(48,SGPreviewDawnArtwork)], UILayoutConstraintAxisHorizontal, 5);
        tiles.distribution = UIStackViewDistributionEqualSpacing;
        UIStackView *body = SGPreviewStack(@[SGPreviewLabel(SGL(@"Home"),20,UIFontWeightBold,UIColor.whiteColor), SGPreviewTile(SGL(@"Filter pills"),@"line.3.horizontal.decrease.circle",nil), tiles], UILayoutConstraintAxisVertical, 10);
        body.translatesAutoresizingMaskIntoConstraints = NO; [wash addSubview:body];
        [NSLayoutConstraint activateConstraints:@[[body.topAnchor constraintEqualToAnchor:wash.topAnchor constant:10], [body.leadingAnchor constraintEqualToAnchor:wash.leadingAnchor constant:10], [body.trailingAnchor constraintEqualToAnchor:wash.trailingAnchor constant:-10]]];
        return wash;
    }
    NSMutableArray *items = [NSMutableArray array];
    NSArray *keys = @[SGHideHomePills, SGHideHomeShortcuts, SGHideHomePromo, SGHideHomePreviews];
    NSArray *icons = @[@"line.3.horizontal.decrease.circle",@"square.grid.2x2",@"rectangle.fill",@"play.rectangle"];
    for (SGModRow *row in rows) {
        NSUInteger i = [keys indexOfObject:row.key ?: @""];
        if (i != NSNotFound && SGPreviewShown(rows,row.key,YES)) [items addObject:SGPreviewTile(SGL(row.title),icons[i],row.key)];
    }
    if (!items.count) [items addObject:SGPreviewLabel(SGL(@"None"),14,UIFontWeightRegular,SGPreviewSecondary())];
    return SGPreviewStack(items, UILayoutConstraintAxisVertical, 8);
}

UIViewController *SGHomeSettingsPage(void) {
    __block __weak UIViewController *weakPage;
    __block __weak SGModRow *weakColor;
    SGModRow *color = SGHomeGradientColorRow(^{ SGScreenPreviewRefresh(weakPage, 0, weakColor); });
    weakColor = color;
    color.dimsWithout = SGKeyHomeGradient;
    NSArray *sections = SGKnownFlags(@[
        SGSection(nil, @[
            SGFormerly(SGNeedsRestart(SGOptionRow(@"Gradient", nil, SGKeyHomeGradient)), @"Show"),
            color,
            choiceRow(@"Strength", SGHomeChoiceStrength),
            choiceRow(@"Height", SGHomeChoiceHeight),
        ]),
        // Home stays loaded, so its sections and pills hide or come back only at the next launch.
        SGNotedSection(@"On Home", @[
            SGShownRow(@"Filter pills", nil, SGHideHomePills),
            SGShownRow(@"Shortcuts grid", nil, SGHideHomeShortcuts),
            SGShownRow(@"Promo cards", nil, SGHideHomePromo),
            SGShownRow(@"Preview cards", nil, SGHideHomePreviews),
        ], SGRestartNote),
        SGNotedSection(@"Spotify's own", @[
            SGFlagRow(@"Pull to refresh", @"ios-home-evopage-impl.pull_to_refresh_enabled"),
        ], @"On forces this feature on. Off lets Spotify decide."),
    ]);
    UIViewController *page = SGScreenPreviewCompactPage(@"Home", nil, sections, nil, @[@"Gradient", @"On Home"], @[@0,@1,@(-1)],214, ^UIView *(NSInteger context, NSArray<SGModRow *> *rows) { return nativePreview(context, rows); });
    weakPage = page; return page;
}
