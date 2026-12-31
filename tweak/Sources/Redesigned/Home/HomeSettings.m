// The redesign's Home page of Mod Settings: Top picks and where its cards come from, what stays on Home, and
// one switch per shelf Home has shown lately (HomeShelves.m). Every switch is read as Home lays out, so a
// change needs a restart (SGRestartNote).
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Settings/SGMotion.h"
#import "Home.h"
#import "Shared/SettingsPreview/ScreenPreview.h"
#import "Shared/PreviewArtwork/SGPreviewArtwork.h"

static NSString *const kFirstShelf = @"First shelf";

static UIView *homePreview(NSInteger context, NSArray<SGModRow *> *rows) {
    NSMutableArray *items = [NSMutableArray array];
    BOOL styled = SGEnabled(SGRKeyHomeLook), top = styled && SGEnabled(SGRKeyHomeTopPicks), glass = styled && SGHidden(SGRKeyHomeGlassTiles);
    if (context == 0) {
        UILabel *title = SGPreviewLabel(SGL(@"Home"), 20, UIFontWeightBold, UIColor.whiteColor); title.accessibilityIdentifier = SGRKeyHomeLook;
        [items addObject:title];
        if (top) {
            if (SGHidden(SGRKeyHomeTopPicksHeading)) {
                UILabel *heading = SGPreviewLabel(SGRHomeTopPicksFrom() ?: SGL(@"Top picks"), 13, UIFontWeightSemibold, UIColor.whiteColor);
                heading.accessibilityIdentifier = SGRKeyHomeTopPicksHeading; [items addObject:heading];
            }
            NSMutableArray *cards = [NSMutableArray array];
            for (NSUInteger i=0;i<3;i++) {
                NSArray *urls=@[SGPreviewStarboyArtwork,SGPreviewAfterHoursArtwork,SGPreviewDawnArtwork];
                UIView *art=SGPreviewRealArt(66,urls[i]);
                UILabel *footer=SGPreviewLabel(@[@"Starboy",@"After Hours",@"Dawn FM"][i],11,UIFontWeightMedium,UIColor.whiteColor);
                if (SGEnabled(SGRKeyHomeTopPicksColour)) { footer.backgroundColor = SGColorRGB((NSInteger[]){0x532334,0x652638,0x244961}[i]); footer.layer.cornerRadius=4; footer.clipsToBounds=YES; }
                UIStackView *card = SGPreviewStack(@[art,footer], UILayoutConstraintAxisVertical, 3); SGPreviewWidth(card,66); [cards addObject:card];
            }
            UIStackView *row = SGPreviewStack(cards,UILayoutConstraintAxisHorizontal,10); row.distribution=UIStackViewDistributionEqualSpacing; row.accessibilityIdentifier=SGRKeyHomeTopPicks; [items addObject:row];
        }
        if (!SGHidden(SGRKeyHomeHideShortcuts)) {
            UIStackView *shortcuts=SGPreviewStack(@[SGPreviewTile(SGL(@"Shortcuts"),@"square.grid.2x2",nil), SGPreviewTile(SGL(@"Liked Songs"),@"heart.fill",nil)],UILayoutConstraintAxisHorizontal,5);
            shortcuts.distribution=UIStackViewDistributionFillEqually; shortcuts.accessibilityIdentifier=SGRKeyHomeGlassTiles;
            if (glass) for (UIView *v in shortcuts.arrangedSubviews) { v.backgroundColor=[UIColor colorWithWhite:1 alpha:0.22];v.layer.cornerRadius=12; }
            [items addObject:shortcuts];
        }
        return SGPreviewStack(items, UILayoutConstraintAxisVertical, 7);
    }
    if (context==1) {
        UILabel *title=SGPreviewLabel(SGL(@"Home"),20,UIFontWeightBold,UIColor.whiteColor); title.accessibilityIdentifier=SGRKeyHomeKeepTitle;
        if (styled && SGHidden(SGRKeyHomePlayingColour)) { title.backgroundColor=SGColorRGB(0x614A71); title.layer.cornerRadius=8; title.clipsToBounds=YES; }
        if (styled && SGHidden(SGRKeyHomeKeepTitle)) title.layer.borderWidth=1,title.layer.borderColor=SGPreviewSecondary().CGColor;
        [items addObject:title];
        if (!SGHidden(SGRKeyHomeHideShortcuts)) [items addObject:SGPreviewTile(SGL(@"Shortcuts"),@"square.grid.2x2",SGRKeyHomeHideShortcuts)];
        if (styled && SGHidden(SGRKeyHomeFridayRing)) [items addObject:SGPreviewTile(SGL(@"Keep the Friday ring turning"),@"arrow.clockwise.circle",SGRKeyHomeFridayRing)];
        if (SGHidden(SGRKeyHomeSongSuggestions)) [items addObject:SGPreviewTile(SGL(@"Song suggestions"),@"music.note.list",SGRKeyHomeSongSuggestions)];
        if (SGHidden(SGRKeyHomePreviews)) [items addObject:SGPreviewTile(SGL(@"Video and playlist previews"),@"play.rectangle",SGRKeyHomePreviews)];
    } else {
        for (SGModRow *row in rows) if ([row.key hasPrefix:SGRKeyHomeShelfHidePrefix] && SGPreviewShown(rows,row.key,YES)) {
            [items addObject:SGPreviewTile(SGL(row.title),@"square.stack",row.key)];
        }
        if (!items.count) [items addObject:SGPreviewLabel(SGL(@"None seen yet"),14,UIFontWeightMedium,SGPreviewSecondary())];
        if (items.count > 5) {
            UIScrollView *scroll = [UIScrollView new]; SGPreviewHeight(scroll, 145);
            UIStackView *list = SGPreviewStack(items, UILayoutConstraintAxisVertical, 5);
            list.translatesAutoresizingMaskIntoConstraints = NO; [scroll addSubview:list];
            [NSLayoutConstraint activateConstraints:@[
                [list.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor],
                [list.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor],
                [list.leadingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor],
                [list.trailingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.trailingAnchor],
                [list.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor]
            ]]; return scroll;
        }
    }
    return SGPreviewStack(items,UILayoutConstraintAxisVertical,5);
}
UIViewController *SGRHomeSettingsPage(void) {
    NSArray<NSString *> *shelves = SGRHomeShelvesSeen();
    NSArray<NSString *> *sources = [@[kFirstShelf] arrayByAddingObjectsFromArray:shelves];
    SGModRow *from = SGMenuRow(@"Cards from", sources, ^NSString *{ return SGRHomeTopPicksFrom() ?: kFirstShelf; }, ^(NSInteger index) {
        SGRestartWillChange(SGRKeyHomeTopPicksFrom, ^id { return SGRHomeTopPicksFrom(); });
        if (index == 0) [NSUserDefaults.standardUserDefaults removeObjectForKey:SGRKeyHomeTopPicksFrom];
        else [NSUserDefaults.standardUserDefaults setObject:sources[(NSUInteger)index] forKey:SGRKeyHomeTopPicksFrom];
        SGPrefsChanged();
    });
    SGModRow *look = SGFormerly(SGSwitchRow(@"Styled Home", @"Top picks, tinted shortcuts and a glass title", SGRKeyHomeLook), @"Home look");
    SGModRow *topPicks = SGRHomeTopPicksRow();
    topPicks.waitsOn = SGRKeyHomeLook;
    from.waitsOn = SGRKeyHomeTopPicks;
    SGModRow *colour = SGSwitchRow(@"Color behind Top picks", nil, SGRKeyHomeTopPicksColour);
    colour.waitsOn = SGRKeyHomeTopPicks;
    SGModRow *heading = SGOptionRow(@"Show Top picks heading", @"The shelf's own heading over its cards", SGRKeyHomeTopPicksHeading);
    heading.waitsOn = SGRKeyHomeTopPicks;
    SGModRow *glass = SGOptionRow(@"Glass shortcut tiles", @"The tiles are clear Liquid Glass, without their cover's color", SGRKeyHomeGlassTiles);
    glass.waitsOn = SGRKeyHomeLook;
    // The wash lives with the Home look (HomeHeader.x).
    SGModRow *playing = SGOptionRow(@"Playing song's color", @"Home takes the color of the song in the player", SGRKeyHomePlayingColour);
    playing.waitsOn = SGRKeyHomeLook;

    NSMutableArray<SGModRow *> *rows = [NSMutableArray array];
    for (NSString *identity in shelves) [rows addObject:SGShownRow(identity, nil, SGRHomeShelfHideKey(identity))];
    if (!rows.count) [rows addObject:SGStatRow(@"None seen yet", ^NSString *{ return @""; })];

    NSMutableArray<SGModRow *> *onHome = [NSMutableArray arrayWithObjects:playing, SGShownRow(@"Shortcuts", nil, SGRKeyHomeHideShortcuts), nil];
    // The title keeps its place with iOS 26's own edge effect (keepTitle, HomeHeader.x).
    if (SGRedesignAvailable()) [onHome addObject:SGOptionRow(@"Title stays on scroll", @"The title, the avatar and the pill stay at the top as Home scrolls under them", SGRKeyHomeKeepTitle)];
    SGModRow *ring = SGOptionRow(@"Keep the Friday ring turning", @"Around the pill at the top, on New Music Friday. Uses more battery", SGRKeyHomeFridayRing);
    ring.info = @"When this is off, the ring turns once when you open Spotify, and again after half an hour away.";
    ring.searchTerms = @[@"New Music Friday", @"Ring", @"Pill", @"Animation", @"Battery"];
    ring.waitsOn = SGRKeyHomeLook;
    [onHome addObject:SGMotionRow(ring)];
    [onHome addObjectsFromArray:@[
        SGOptionRow(@"Song suggestions", @"Spotify's carousel of songs to try, when Home offers one", SGRKeyHomeSongSuggestions),
        SGOptionRow(@"Video and playlist previews", @"The cards that play as Home scrolls", SGRKeyHomePreviews),
    ]];

    NSArray *sections = @[
        SGNotedSection(nil, @[look, glass, topPicks, from, colour, heading],
                       @"A shelf Home does not show today leaves Top picks off until it is back."),
        SGSection(@"On Home", onHome),
        SGNotedSection(@"Shelves", rows, @"The shelves Home has shown in the last 30 days. A shelf is known by its heading, so one "
                                         @"Spotify names differently in another language is listed again."),
    ];
    return SGScreenPreviewCompactPage(@"Home", SGRestartNote, sections, nil, @[@"Top picks", @"On Home", @"Shelves"], @[@0,@1,@2],214, ^UIView *(NSInteger context, NSArray<SGModRow *> *all) { return homePreview(context, all); });
}
