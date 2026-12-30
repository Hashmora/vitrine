#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Redesigned/Kit/SGRMiniatures.h"
#import "Redesigned/Playlist/Playlist.h"
#import "Library.h"
#import "Shared/SettingsPreview/ScreenPreview.h"

static UIView *librarySample(NSInteger context) {
    NSMutableArray *items = [NSMutableArray array];
    UILabel *title = SGPreviewLabel(SGL(@"Library"),20,UIFontWeightBold,UIColor.whiteColor);
    if (SGHidden(SGRKeyLibraryPlayingColour)) { title.backgroundColor=SGColorRGB(0x5C456B); title.layer.cornerRadius=8; title.clipsToBounds=YES; }
    title.accessibilityIdentifier=SGRKeyLibraryPlayingColour; [items addObject:title];
    if (context==3) {
        UIImageView *cover=[[UIImageView alloc] initWithImage:SGRLikedSongsPicture(SGInt(SGRKeyLikedColors,0),64)];
        SGPreviewWidth(cover,64); SGPreviewHeight(cover,64); cover.layer.cornerRadius=8; cover.clipsToBounds=YES; cover.accessibilityIdentifier=@"Liked Songs colors";
        [items addObject:SGPreviewStack(@[cover,SGPreviewLabel(SGL(@"Liked Songs"),17,UIFontWeightBold,UIColor.whiteColor)],UILayoutConstraintAxisHorizontal,12)];
        UIView *chips=SGPreviewTile(SGL(@"Glass playlist chips"),@"capsule",SGRKeyPlaylistGlassChips);
        UIView *add=SGPreviewTile(SGL(@"Glass add buttons"),@"plus",SGRKeyGlassAddButtons);
        if (SGHidden(SGRKeyPlaylistGlassChips)) chips.layer.cornerRadius=12,chips.backgroundColor=[UIColor colorWithWhite:1 alpha:0.22];
        if (SGHidden(SGRKeyGlassAddButtons)) add.layer.cornerRadius=12,add.backgroundColor=[UIColor colorWithWhite:1 alpha:0.22];
        [items addObjectsFromArray:@[chips,add]];
        return SGPreviewStack(items,UILayoutConstraintAxisVertical,7);
    }
    UIStackView *filters=SGPreviewStack(@[SGPreviewTile(SGL(@"Playlists"),@"music.note.list",nil),SGPreviewTile(SGL(@"Artists"),@"person.fill",nil),SGPreviewTile(SGL(@"Albums"),@"square.stack",nil)],UILayoutConstraintAxisHorizontal,5);
    filters.distribution=UIStackViewDistributionFillEqually; [items addObject:filters];
    if (context==2 || SGHidden(SGRKeyLibraryPinnedRow)) {
        BOOL row=SGHidden(SGRKeyLibraryPinnedRow);
        NSMutableArray *pins=[NSMutableArray array];
        for(NSUInteger i=0;i<3;i++) {
            if(row) [pins addObject:SGPreviewArt(43,i,@"pin.fill")];
            else [pins addObject:SGPreviewTile(@[@"Dawn",@"Sol",@"Nova"][i],@"pin.fill",nil)];
        }
        UIStackView *strip=SGPreviewStack(pins,row?UILayoutConstraintAxisHorizontal:UILayoutConstraintAxisVertical,5);
        if(row) strip.distribution=UIStackViewDistributionEqualSpacing; strip.accessibilityIdentifier=SGRKeyLibraryPinnedRow;
        [items addObject:strip];
    }
    if(context!=2) {
        if(context==1) {
            UIStackView *grid=SGPreviewStack(@[SGPreviewArt(SGHidden(SGRKeyLibraryPinnedRow)?43:65,0,@"music.note"),SGPreviewArt(SGHidden(SGRKeyLibraryPinnedRow)?43:65,1,@"person.fill"),SGPreviewArt(SGHidden(SGRKeyLibraryPinnedRow)?43:65,2,@"square.stack")],UILayoutConstraintAxisHorizontal,7);
            grid.distribution=UIStackViewDistributionEqualSpacing; [items addObject:grid];
        } else {
            for(NSUInteger i=0;i<(SGHidden(SGRKeyLibraryPinnedRow)?1:2);i++) [items addObject:SGPreviewStack(@[SGPreviewArt(29,i,@"music.note"),SGPreviewLabel(@[@"Dawn",@"Sol"][i],14,UIFontWeightSemibold,UIColor.whiteColor),SGPreviewIcon(@"ellipsis",SGPreviewSecondary(),16)],UILayoutConstraintAxisHorizontal,8)];
        }
        [items addObject:SGPreviewLabel(SGL(@"Layout preview only"),11,UIFontWeightRegular,SGPreviewSecondary())];
    }
    return SGPreviewStack(items,UILayoutConstraintAxisVertical,5);
}

UIViewController *SGRLibrarySettingsPage(void) {
    SGModRow *chips = SGOptionRow(@"Glass playlist chips", @"Liked Songs' genres and a playlist's Add, Mix and Edit on Liquid Glass", SGRKeyPlaylistGlassChips);
    chips.visible = ^BOOL { return SGRedesignAvailable(); };
    SGModRow *add = SGOptionRow(@"Glass add buttons", @"Add songs in a playlist and Import in Local Files on Liquid Glass", SGRKeyGlassAddButtons);
    add.visible = ^BOOL { return SGRedesignAvailable(); };
    SGModRow *pinned = SGOptionRow(@"Pinned items in a row", @"Large covers above the list in Your Library, scrolled sideways", SGRKeyLibraryPinnedRow);
    pinned.visible = ^BOOL { return SGRLibraryPinnedRowAvailable(); };
    SGModRow *liked = SGAppliesAtOnce(SGPictureRow(@"Liked Songs colors",
        @[@"Spotify", @"Sunset", @"Ocean", @"Forest", @"Berry", @"Graphite", @"Accent"],
        ^NSInteger { return SGInt(SGRKeyLikedColors, 0); },
        ^(NSInteger index) {
            UIImage *before = SGRLikedSongsCover();
            SGSetInt(SGRKeyLikedColors, index);
            SGRLikedSongsCoverChanged();
            SGRLikedCoversChanged(before, SGRLikedSongsCover());
        },
        // The cover is square and the card is not: drawn square, the card cuts its sides.
        ^UIImage *(NSInteger index, CGSize size) { return SGRLikedSongsPicture(index, size.height); }));
    NSArray *sections = @[
        SGSection(@"List", @[SGRWithLooks(SGOptionRow(@"Playing song's color", @"Your Library takes the color of the song in the player", SGRKeyLibraryPlayingColour),
                         SGRMiniatureLibrary, SGRMiniatureLibraryColor)]),
        SGSection(@"Pinned items", @[pinned]),
        SGSection(@"Playlists", @[liked, chips, add]),
    ];
    return SGScreenPreviewPage(@"Library", SGRestartNote, sections, @"To move a pinned item in Your Library, hold it until it lifts, then drag right away. The order stays on this device.", @[@"List",@"Grid",@"Pinned items",@"Playlists"], @[@0,@2,@3], ^UIView *(NSInteger context, NSArray<SGModRow *> *rows) { return librarySample(context); });
}
