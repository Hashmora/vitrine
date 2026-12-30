#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Home.h"
#import "Shared/SettingsPreview/ScreenPreview.h"
#import "Shared/Flags/Flags.h"

// Grayed out while the gradient is off, and set all the same: it can be made ready before it is turned on.
static SGModRow *choiceRow(NSString *title, SGHomeChoice choice) {
    SGModRow *row = SGPickRow(title, nil, SGHomeChoiceKey(choice), SGHomeChoiceNames(choice), SGHomeChoiceDefault(choice));
    row.dimsWithout = SGKeyHomeGradient;
    return row;
}

UIViewController *SGLibrarySettingsPage(void) {
    NSArray *sections = SGKnownFlags(@[
        SGNotedSection(nil, @[
            SGFlagRow(@"Denser rows", @"ios-feature-yourlibaryx.denser_rows_enabled"),
            SGFlagRow(@"Sort playlists by recently updated", @"ios-feature-yourlibaryx.recently_updated_playlists_sort_enabled"),
            SGFlagRow(@"Sort artists by recently updated", @"ios-feature-yourlibaryx.recently_updated_artists_sort_enabled"),
            SGFlagRow(@"Recents", @"ios-feature-yourlibaryx.recents_enabled"),
            SGFlagRow(@"Recents sort order", @"ios-feature-yourlibaryx.recents_sort_order_enabled"),
            SGFlagRow(@"Library settings", @"ios-feature-yourlibaryx.library_settings_enabled"),
            SGFlagRow(@"Library Pro", @"ios-feature-yourlibaryx.your_library_pro_enabled"),
        ], @"On forces this feature on. Off lets Spotify decide."),
    ]);
    // Native Library settings are remote flags; a local demonstration must neither force nor
    // imply that a server-gated capability is enabled. The layout selector is preview-only.
    return SGScreenPreviewPage(@"Library", nil, sections, @"To move a pinned item in Your Library, hold it until it lifts, then drag right away. The order stays on this device.", @[@"List",@"Compact",@"Grid"], @[@(-1)], ^UIView *(NSInteger context, NSArray<SGModRow *> *rows) {
        NSMutableArray *items=[NSMutableArray arrayWithObject:SGPreviewLabel(SGL(@"Library"),20,UIFontWeightBold,UIColor.whiteColor)];
        UIStackView *chips=SGPreviewStack(@[SGPreviewTile(SGL(@"Playlists"),@"music.note.list",nil),SGPreviewTile(SGL(@"Artists"),@"person.fill",nil)],UILayoutConstraintAxisHorizontal,6);
        chips.distribution=UIStackViewDistributionFillEqually; [items addObject:chips];
        if(context==2) {
            UIStackView *grid=SGPreviewStack(@[SGPreviewArt(62,0,@"music.note"),SGPreviewArt(62,1,@"person.fill"),SGPreviewArt(62,2,@"square.stack")],UILayoutConstraintAxisHorizontal,8);
            grid.distribution=UIStackViewDistributionEqualSpacing;[items addObject:grid];
        } else {
            for(NSUInteger i=0;i<3;i++) [items addObject:SGPreviewStack(@[SGPreviewArt(context?22:31,i,@"music.note"),SGPreviewLabel(@[@"Dawn",@"Sol",@"Nova"][i],14,UIFontWeightMedium,UIColor.whiteColor)],UILayoutConstraintAxisHorizontal,8)];
        }
        [items addObject:SGPreviewLabel(SGL(@"Layout preview only"),11,UIFontWeightRegular,SGPreviewSecondary())];
        return SGPreviewStack(items,UILayoutConstraintAxisVertical,5);
    });
}

UIViewController *SGHomeSettingsPage(void) {
    SGModRow *color = SGHomeGradientColorRow();
    color.dimsWithout = SGKeyHomeGradient;
    return [[SGModPage alloc] initWithTitle:@"Home" intro:nil sections:SGKnownFlags(@[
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
    ]) footer:nil];
}
