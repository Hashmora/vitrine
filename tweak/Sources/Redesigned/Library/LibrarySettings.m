#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"
#import "Redesigned/Kit/SGRMiniatures.h"
#import "Redesigned/Playlist/Playlist.h"
#import "Library.h"
#import "Shared/SettingsPreview/ScreenPreview.h"
#import "Shared/PreviewArtwork/SGPreviewArtwork.h"

static SGModRow *likedChipsRow(void) {
    SGModRow *row = SGOptionRow(@"Glass playlist chips", @"Liked Songs' genres and a playlist's Add, Mix and Edit on Liquid Glass", SGRKeyPlaylistGlassChips);
    row.visible = ^BOOL { return SGRedesignAvailable(); };
    return row;
}
static SGModRow *likedAddRow(void) {
    SGModRow *row = SGOptionRow(@"Glass add buttons", @"Add songs in a playlist and Import in Local Files on Liquid Glass", SGRKeyGlassAddButtons);
    row.visible = ^BOOL { return SGRedesignAvailable(); };
    return row;
}
static SGModRow *likedColorRow(void) {
    return SGAppliesAtOnce(SGPictureRow(@"Liked Songs colors",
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
}

static UIView *likedChip(NSString *label, BOOL glass, BOOL selected, NSString *identifier) {
    UILabel *word=SGPreviewLabel(label,11,UIFontWeightSemibold,UIColor.whiteColor);
    word.textAlignment=NSTextAlignmentCenter;
    UIStackView *chip=SGPreviewStack(@[word],UILayoutConstraintAxisHorizontal,0);
    chip.layoutMarginsRelativeArrangement=YES;chip.layoutMargins=UIEdgeInsetsMake(2,7,2,7);
    chip.backgroundColor=selected?[UIColor colorWithWhite:1 alpha:.29]:[UIColor colorWithWhite:1 alpha:glass?.16:.09];
    chip.layer.cornerRadius=glass?13:7;chip.layer.borderColor=[UIColor colorWithWhite:1 alpha:glass?.25:0].CGColor;
    chip.layer.borderWidth=glass?1:0;chip.accessibilityIdentifier=identifier;SGPreviewHeight(chip,26);
    return chip;
}
// A fixed public album-image sample, not the user's saved tracks. Never reads
// account or playback data; no music is fetched or played.
static UIView *likedTrackArt(CGFloat size,NSString *url) {
    UIView *plate=[UIView new];plate.layer.cornerRadius=4;plate.clipsToBounds=YES;plate.backgroundColor=SGColorRGB(0x22242B);
    SGPreviewWidth(plate,size);SGPreviewHeight(plate,size);
    UIImageView *cover=[UIImageView new];cover.contentMode=UIViewContentModeScaleAspectFill;cover.clipsToBounds=YES;cover.image=SGPreviewCachedArtwork(url);
    cover.translatesAutoresizingMaskIntoConstraints=NO;[plate addSubview:cover];
    [NSLayoutConstraint activateConstraints:@[[cover.leadingAnchor constraintEqualToAnchor:plate.leadingAnchor],[cover.trailingAnchor constraintEqualToAnchor:plate.trailingAnchor],[cover.topAnchor constraintEqualToAnchor:plate.topAnchor],[cover.bottomAnchor constraintEqualToAnchor:plate.bottomAnchor]]];
    __weak UIImageView *weak=cover;SGPreviewLoadArtwork(url,^(UIImage *image){weak.image=image;});
    return plate;
}
static UIView *likedSong(NSInteger index,BOOL compact) {
    NSArray *titles=@[@"Starboy",@"Blinding Lights",@"The Hills"];
    NSArray *images=@[SGPreviewStarboyArtwork,SGPreviewAfterHoursArtwork,SGPreviewBeautyArtwork];
    UILabel *title=SGPreviewLabel(titles[index],12,UIFontWeightSemibold,UIColor.whiteColor);
    UILabel *artist=SGPreviewLabel(@"The Weeknd",10,UIFontWeightRegular,SGPreviewSecondary());
    UIStackView *names=SGPreviewStack(compact?@[title]:@[title,artist],UILayoutConstraintAxisVertical,1);
    UIImageView *mark=SGPreviewIcon(@"checkmark.circle.fill",SGAccentMark(),14);
    UILabel *time=SGPreviewLabel(@[@"3:50",@"3:20",@"4:02"][index],10,UIFontWeightRegular,SGPreviewSecondary());
    time.textAlignment=NSTextAlignmentRight;SGPreviewWidth(time,30);
    UIStackView *line=SGPreviewStack(@[likedTrackArt(compact?21:28,images[index]),names,time,mark],UILayoutConstraintAxisHorizontal,6);
    line.accessibilityIdentifier=compact?@"liked-compact-sample":@"liked-track-sample";
    return line;
}
static UIView *likedPlayButton(void) {
    UILabel *title=SGPreviewLabel(SGL(@"Play"),12,UIFontWeightSemibold,SGColorRGB(0x181818));title.textAlignment=NSTextAlignmentCenter;
    UIStackView *pair=SGPreviewStack(@[SGPreviewIcon(@"play.fill",SGColorRGB(0x181818),10),title],UILayoutConstraintAxisHorizontal,5);
    pair.alignment=UIStackViewAlignmentCenter;pair.layoutMarginsRelativeArrangement=YES;
    pair.layoutMargins=UIEdgeInsetsMake(2,12,2,12);pair.backgroundColor=UIColor.whiteColor;
    pair.layer.cornerRadius=13;SGPreviewHeight(pair,26);return pair;
}
@interface SGLikedPreviewWash : UIView
@end
@implementation SGLikedPreviewWash
+ (Class)layerClass{return CAGradientLayer.class;}
@end
static UIColor *likedCorner(UIImage *picture,BOOL end){
    CGImageRef image=picture.CGImage;if(!image)return SGColorRGB(0x47474C);
    size_t width=CGImageGetWidth(image),height=CGImageGetHeight(image);
    if(!width||!height)return SGColorRGB(0x47474C);
    CGImageRef pixel=CGImageCreateWithImageInRect(image,CGRectMake(end?width-1:0,end?height-1:0,1,1));
    if(!pixel)return SGColorRGB(0x47474C);
    uint8_t rgba[4]={0};CGColorSpaceRef space=CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx=CGBitmapContextCreate(rgba,1,1,8,4,space,kCGImageAlphaPremultipliedLast|kCGBitmapByteOrder32Big);
    if(ctx){CGContextDrawImage(ctx,CGRectMake(0,0,1,1),pixel);CGContextRelease(ctx);}
    CGColorSpaceRelease(space);CGImageRelease(pixel);
    return [UIColor colorWithRed:rgba[0]/255.0 green:rgba[1]/255.0 blue:rgba[2]/255.0 alpha:1];
}
static UIView *likedSample(NSInteger context) {
    NSInteger choice=SGInt(SGRKeyLikedColors,0);BOOL glass=SGHidden(SGRKeyPlaylistGlassChips),addGlass=SGHidden(SGRKeyGlassAddButtons);
    UIImage *picture=SGRLikedSongsPicture(choice,96);
    UIImageView *cover=[[UIImageView alloc]initWithImage:picture];cover.contentMode=UIViewContentModeScaleAspectFill;cover.clipsToBounds=YES;cover.layer.cornerRadius=8;
    cover.accessibilityIdentifier=@"Liked Songs colors";SGPreviewWidth(cover,48);SGPreviewHeight(cover,48);
    UILabel *title=SGPreviewLabel(SGL(@"Liked Songs"),16,UIFontWeightBold,UIColor.whiteColor);
    UILabel *count=SGPreviewLabel([NSString stringWithFormat:@"%@ · 11:12",[NSString stringWithFormat:SGL(@"%lu tracks"),(unsigned long)3]],11,UIFontWeightRegular,SGPreviewSecondary());
    UIStackView *name=SGPreviewStack(@[title,count],UILayoutConstraintAxisVertical,3);
    UIView *miniHeader=SGPreviewStack(@[cover,name],UILayoutConstraintAxisHorizontal,10);
    UIView *buttons=SGPreviewStack(@[likedChip(SGL(@"Shuffle"),YES,NO,nil),likedPlayButton(),
        likedChip(SGL(@"Add songs"),addGlass,NO,SGRKeyGlassAddButtons)],UILayoutConstraintAxisHorizontal,6);
    UIView *filters=SGPreviewStack(@[likedChip(SGL(@"Rock"),glass,YES,SGRKeyPlaylistGlassChips),likedChip(@"Jazz",glass,NO,nil),likedChip(SGL(@"Downloaded"),glass,NO,nil)],UILayoutConstraintAxisHorizontal,5);
    ((UIStackView*)filters).distribution=UIStackViewDistributionFillEqually;
    UIView *find=SGPreviewStack(@[SGPreviewTile(SGL(@"Find on this page"),@"magnifyingglass",nil),
        SGPreviewTile(SGL(@"Sort"),@"arrow.up.arrow.down",nil)],UILayoutConstraintAxisHorizontal,5);
    ((UIStackView*)find).distribution=UIStackViewDistributionFillProportionally;
    NSMutableArray *parts=[NSMutableArray new];
    if(context==0){
        [parts addObjectsFromArray:@[miniHeader,buttons,likedSong(0,NO)]];
    }else if(context==1){
        [parts addObject:count];[parts addObjectsFromArray:@[filters,find,buttons,likedSong(0,YES)]];
    }else if(context==2){
        [parts addObjectsFromArray:@[count,find,likedSong(0,NO),likedSong(1,NO),likedSong(2,NO)]];
    }else{
        UIStackView *normal=SGPreviewStack(@[SGPreviewLabel(SGL(@"List"),13,UIFontWeightSemibold,UIColor.whiteColor),likedSong(0,NO)],UILayoutConstraintAxisVertical,5);
        UIStackView *compact=SGPreviewStack(@[SGPreviewLabel(SGL(@"Compact"),13,UIFontWeightSemibold,UIColor.whiteColor),likedSong(1,YES),likedSong(2,YES)],UILayoutConstraintAxisVertical,5);
        [parts addObjectsFromArray:@[normal,compact]];
    }
    UIStackView *stack=SGPreviewStack(parts,UILayoutConstraintAxisVertical,5);
    // Follows the chosen cover in this illustrative card, without reading the user's library.
    UIView *surface=[UIView new];surface.layer.cornerRadius=21;surface.layer.cornerCurve=kCACornerCurveContinuous;surface.clipsToBounds=YES;
    SGLikedPreviewWash *tint=[SGLikedPreviewWash new];tint.alpha=.29;
    CAGradientLayer *wash=(CAGradientLayer*)tint.layer;wash.colors=@[(id)likedCorner(picture,NO).CGColor,(id)likedCorner(picture,YES).CGColor];wash.startPoint=CGPointZero;wash.endPoint=CGPointMake(1,1);
    tint.translatesAutoresizingMaskIntoConstraints=NO;stack.translatesAutoresizingMaskIntoConstraints=NO;
    [surface addSubview:tint];[surface addSubview:stack];tint.accessibilityIdentifier=@"liked-cover-tint";
    [NSLayoutConstraint activateConstraints:@[
        [tint.leadingAnchor constraintEqualToAnchor:surface.leadingAnchor],[tint.trailingAnchor constraintEqualToAnchor:surface.trailingAnchor],
        [tint.topAnchor constraintEqualToAnchor:surface.topAnchor],[tint.bottomAnchor constraintEqualToAnchor:surface.bottomAnchor],
        [stack.leadingAnchor constraintEqualToAnchor:surface.leadingAnchor constant:12],[stack.trailingAnchor constraintEqualToAnchor:surface.trailingAnchor constant:-12],
        [stack.topAnchor constraintEqualToAnchor:surface.topAnchor constant:10],[stack.bottomAnchor constraintLessThanOrEqualToAnchor:surface.bottomAnchor constant:-10]
    ]];
    return surface;
}
UIViewController *SGRLikedSongsSettingsPage(void) {
    return SGScreenCompactPreviewPage(@"Liked Songs",nil,@[
        SGSection(@"Header",@[likedColorRow()]),
        SGNotedSection(@"Filters",@[likedChipsRow(),likedAddRow()],@"These options also apply to playlists. Other layouts, counts and track names are illustrative."),
    ],SGRestartNote,@[@"Header",@"Filters",@"Tracks",@"Layout"],@[@0,@1],^UIView*(NSInteger context,NSArray<SGModRow*>*rows){return likedSample(context);});
}

UIViewController *SGRLibrarySettingsPage(void) {
    SGModRow *pinned = SGOptionRow(@"Pinned items in a row", @"Large covers above the list in Your Library, scrolled sideways", SGRKeyLibraryPinnedRow);
    pinned.visible = ^BOOL { return SGRLibraryPinnedRowAvailable(); };
    SGModRow *chips=likedChipsRow(),*add=likedAddRow(),*liked=likedColorRow();
    return [[SGModPage alloc] initWithTitle:@"Library" intro:SGRestartNote sections:@[
        SGSection(nil, @[
            SGRWithLooks(SGOptionRow(@"Playing song's color", @"Your Library takes the color of the song in the player", SGRKeyLibraryPlayingColour),
                         SGRMiniatureLibrary, SGRMiniatureLibraryColor),
            pinned,
            SGPageRow(@"Liked Songs", ^UIViewController *{return SGRLikedSongsSettingsPage();}),
            liked,
            chips,
            add,
        ]),
    ] footer:@"To move a pinned item in Your Library, hold it until it lifts, then drag right away. The order stays on this device."];
}
