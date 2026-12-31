#import <UIKit/UIGestureRecognizerSubclass.h>
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Settings/SGPageStyle.h"
#import "Shared/AlbumQueue/AlbumQueue.h"
#import "Shared/Haptics/Haptics.h"
#import "Shared/Navigation/Links.h"
#import "Shared/Player/Autoplay.h"
#import "Shared/Player/PlayerState.h"
#import "Shared/Player/PlayerVoice.h"
#import "Shared/Player/SGLastTrack.h"
#import "Shared/Player/SGQueueEdit.h"
#import "Shared/SpotifyMetadata/SGShowCover.h"
#import "Shared/SpotifyMetadata/SGSongCovers.h"
#import "Shared/SpotifyMetadata/SpotifyMetadata.h"
#import "Shared/VitrineDJ/SGDJMessages.h"
#import "Player.h"
#import "PlayerQueue.h"
#import "QueueQuickControls.h"
#import "Shared/AutoMix/AutoMix.h"
#import "Shared/Player/SleepTimer.h"
#import "Shared/AdBlock/AdBlock.h"

static const CGFloat kCover = SGSongCoverSide, kRowPadding = 4, kFade = 16;
static const NSUInteger kAskedAtOnce = 50;
// Restart-only restriction overrides must never become authorization for new controls,
// even when their setting is changed before the app is restarted.
static BOOL sgQueueTrustedAtLoad;
void SGRQueueNoteLaunch(void){sgQueueTrustedAtLoad=!SGHidden(SGKeyFakePremium);}

@interface SPTPlayerQueueImplementation : NSObject <NSCopying>
@property (nonatomic, readonly) SPTPlayerTrack *track;
@property (nonatomic, copy) NSArray<SPTPlayerTrack *> *prevTracks, *nextTracks;
@end
@interface SPTPlayerTrack (SGRQueue)
+ (instancetype)trackWithURI:(NSURL *)uri andUID:(NSString *)uid;
@end
@interface SPTask : NSObject
- (id)addCallback:(void (^)(id value))callback;
- (id)addErrorCallback:(void (^)(NSError *error))callback;
@end
@protocol SGRQueuePlayer <SPTPlayer>
- (void)getQueueWithCallback:(void (^)(SPTPlayerQueueImplementation *queue))callback;
- (SPTask *)setQueue:(SPTPlayerQueueImplementation *)queue;
- (SPTask *)addToQueue:(SPTPlayerTrack *)track;
- (void)addPlayerQueueObserver:(id)observer;
- (void)removePlayerQueueObserver:(id)observer;
- (id)skipToPreviousTrackWithOptions:(id)options track:(SPTPlayerTrack *)track;
@end

NSString *SGRPlayerQueueTaken(void) {
    SPTPlayerState *state = SGPlayerState();
    NSString *context = SGURIString(state.contextURI), *jam = state.options.modes[@"jam"];
    if (SGPlayerVoice() || [context hasPrefix:@"spotify:internal:"] || [context isEqualToString:SGDJPlaylistURI]) return @"the DJ plays";
    // Spotify's DJ under another address, as DJQueueState.inc's isDJSession tells it.
    if ([context hasPrefix:@"spotify:playlist:"] && state.track.metadata[@"segment"]) return @"the DJ plays";
    return jam && ![jam isEqualToString:@"off"] ? @"in a Jam" : nil;
}

BOOL SGRPlayerQueueFits(void) {
    if (!SGEnabled(SGRKeyPlayerQueue) || !SGPlayerState().track || SGRPlayerQueueTaken()) return NO;
    static BOOL has;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        Class queue = NSClassFromString(@"SPTPlayerQueueImplementation"), task = NSClassFromString(@"SPTask");
        id player = SGPlayer();
        has = [queue instancesRespondToSelector:@selector(copyWithZone:)] && [queue instancesRespondToSelector:@selector(prevTracks)]
           && [queue instancesRespondToSelector:@selector(setNextTracks:)] && [task instancesRespondToSelector:@selector(addCallback:)]
           && [task instancesRespondToSelector:@selector(addErrorCallback:)]
           && [NSClassFromString(@"SPTPlayerTrack") respondsToSelector:@selector(trackWithURI:andUID:)];
        for (NSString *selector in @[@"getQueueWithCallback:", @"setQueue:", @"addToQueue:", @"addPlayerQueueObserver:", @"removePlayerQueueObserver:",
                                     @"skipToNextTrackWithOptions:track:", @"skipToPreviousTrackWithOptions:track:"])
            has = has && [player respondsToSelector:NSSelectorFromString(selector)];
        if (!has) SGLog(@"redesign queue: this Spotify lacks what the list needs, its own page opens");
    });
    return has;
}

#pragma mark - what Spotify's queue leaves out

// Songs far down the queue come as an address alone.
@interface SGRQueueSong : NSObject
@property (nonatomic, copy) NSString *title, *artist;             // the artist of an episode is its show
@property (nonatomic, copy) NSString *albumURI, *artistURI, *showURI;
@property (nonatomic) NSURL *cover;
@end
@implementation SGRQueueSong
@end

// spotify.metadata.Track, .Artist and .Album.
enum { kTrackName = 2, kTrackAlbum = 3, kTrackArtist = 4, kID = 1, kArtistName = 2 };

static SGRQueueSong *songIn(NSArray<SGPBField *> *track) {
    SGRQueueSong *song = [SGRQueueSong new];
    song.title = SGPBText(SGPBFirst(track, kTrackName));
    NSMutableArray<NSString *> *artists = [NSMutableArray array];
    for (SGPBField *field in track) {
        NSString *name = field.number == kTrackArtist ? SGPBText(SGPBFirst(SGPBParse(field.payload), kArtistName)) : nil;
        if (name.length) [artists addObject:name];
    }
    song.artist = [artists componentsJoinedByString:@", "];
    song.artistURI = SGMetadataURI(@"artist", SGPBFirst(SGPBParse(SGPBFirst(track, kTrackArtist).payload), kID).payload);
    song.albumURI = SGMetadataURI(@"album", SGPBFirst(SGPBParse(SGPBFirst(track, kTrackAlbum).payload), kID).payload);
    NSString *cover = SGTrackCoverIn(track);
    if (cover) song.cover = SGSongCoverURL(cover);
    return song;
}

// spotify.metadata.Episode and .Show.
enum { kEpisodeName = 2, kEpisodeShow = 71, kShowName = 2 };

static SGRQueueSong *episodeIn(NSArray<SGPBField *> *episode) {
    SGRQueueSong *song = [SGRQueueSong new];
    NSArray<SGPBField *> *show = SGPBParse(SGPBFirst(episode, kEpisodeShow).payload);
    song.title = SGPBText(SGPBFirst(episode, kEpisodeName));
    song.artist = SGPBText(SGPBFirst(show, kShowName));
    song.showURI = SGMetadataURI(@"show", SGPBFirst(show, kID).payload);
    NSString *cover = SGEpisodeCoverIn(episode);
    if (cover) song.cover = SGSongCoverURL(cover);
    return song;
}

static BOOL isEpisode(NSString *address) {
    return [address hasPrefix:@"spotify:episode:"];
}

// An episode has its show where a song has its album.
static NSString *showOf(SPTPlayerTrack *episode) {
    NSString *show = SGURIString(episode.metadata[@"album_uri"]);
    return [show hasPrefix:@"spotify:show:"] ? show : nil;
}

#pragma mark - the list

// What played has no part of its own: it is not in Spotify's list of what comes.
static const NSInteger kPlayed = -1, kHeading = -2;

@interface SGRQueueCell : UICollectionViewListCell
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic) CGFloat queueOcclusion;
// Made when VoiceOver asks: what a row offers changes with its place, and a move fills no row anew.
@property (nonatomic, copy) NSArray<UIAccessibilityCustomAction *> *(^actions)(void);
@end
@implementation SGRQueueCell
- (void)prepareForReuse { [super prepareForReuse]; SGRQueueResetEntry(self); self.queueOcclusion=0; }
- (void)setQueueOcclusion:(CGFloat)points {
    _queueOcclusion=fmax(0,fmin(self.bounds.size.height,points));
    if(_queueOcclusion<.25){
        if([self.layer.mask.name isEqualToString:@"vitrine.queue.occlusion"])self.layer.mask=nil;
        self.accessibilityElementsHidden=NO;return;
    }
    CALayer *mask=[self.layer.mask.name isEqualToString:@"vitrine.queue.occlusion"]?self.layer.mask:nil;
    if(!mask){mask=[CALayer layer];mask.name=@"vitrine.queue.occlusion";mask.backgroundColor=UIColor.blackColor.CGColor;self.layer.mask=mask;}
    mask.frame=CGRectMake(0,_queueOcclusion,self.bounds.size.width,fmax(0,self.bounds.size.height-_queueOcclusion));
    self.accessibilityElementsHidden=_queueOcclusion>=self.bounds.size.height-.5;
}
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    return point.y>=_queueOcclusion&&[super pointInside:point withEvent:event];
}
- (NSArray<UIAccessibilityCustomAction *> *)accessibilityCustomActions { return self.actions(); }
@end

// The player's own pan, which pulls it down, takes a sideways drag as well, before a row's swipe can. A swipe also waits for
// it, so making it wait stops both: it is off while a finger is on the list, as it is for the volume (PlayerVolume.m).
@interface SGRQueueHold : UIGestureRecognizer
@end
@implementation SGRQueueHold {
    NSMutableArray<UIGestureRecognizer *> *_off;
    NSUInteger _fingers;
}
- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    _fingers += touches.count;
    if (_off) return;
    _off = [NSMutableArray array];
    for (UIView *view = self.view.superview; view; view = view.superview)
        for (UIGestureRecognizer *recognizer in view.gestureRecognizers) {
            if (!recognizer.enabled || ![recognizer isKindOfClass:UIPanGestureRecognizer.class]) continue;
            recognizer.enabled = NO;
            [_off addObject:recognizer];
        }
}
- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    _fingers -= MIN(_fingers, touches.count);
    if (!_fingers) self.state = UIGestureRecognizerStateFailed;
}
- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event { self.state = UIGestureRecognizerStateFailed; }
// Another recognizer, a scroll or a swipe, does not stop this one.
- (BOOL)canBePreventedByGestureRecognizer:(UIGestureRecognizer *)other { return NO; }
- (void)reset {
    [super reset];
    _fingers = 0;
    for (UIGestureRecognizer *recognizer in _off) recognizer.enabled = YES;
    _off = nil;
}
- (void)dealloc {
    for (UIGestureRecognizer *recognizer in _off) recognizer.enabled = YES;
}
@end

@interface UICollectionView (SGRQueue)
- (id)_contextMenuInteraction:(UIContextMenuInteraction *)interaction styleForMenuWithConfiguration:(UIContextMenuConfiguration *)configuration;
@end
@interface SGRQueueList : UICollectionView
@property(nonatomic,copy)void(^didLayout)(void);
@end
@implementation SGRQueueList
- (void)layoutSubviews {[super layoutSubviews];if(self.didLayout)self.didLayout();}
- (id)_contextMenuInteraction:(UIContextMenuInteraction *)interaction styleForMenuWithConfiguration:(UIContextMenuConfiguration *)configuration {
    id style = [UICollectionView instancesRespondToSelector:_cmd] ? [super _contextMenuInteraction:interaction styleForMenuWithConfiguration:configuration] : nil;
    return SGRMenuStyle(style, self);
}
@end

// The switch at the end of the Autoplay heading. The whole of this is the switch to a finger.
@interface SGRQueueSwitch : UIView
@property (nonatomic, readonly) UISwitch *control;
@end
@implementation SGRQueueSwitch
- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _control = [UISwitch new];
    _control.onTintColor = SGRPlayerLitColor();
    _control.accessibilityLabel = SGL(@"Autoplay");
    [self addSubview:_control];
    return self;
}
- (CGSize)sizeThatFits:(CGSize)size { return CGSizeMake(_control.bounds.size.width, 44); }
// On the title's line, whose margins are 12 and 6.
- (void)layoutSubviews {
    [super layoutSubviews];
    _control.center = CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds) + 3);
}
// A touch beside the switch is given to the part of it that takes touches, which is not the UISwitch itself.
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    return [self pointInside:point withEvent:event] ? [_control hitTest:CGPointMake(CGRectGetMidX(_control.bounds), CGRectGetMidY(_control.bounds)) withEvent:event] : nil;
}
@end

@interface SGRQueueView () <SGQueueEditPlayer, SGPlayerStateObserver, SGAutoplayObserver, UICollectionViewDelegate>
- (void)updateScrollHeading;
- (void)positionFutureBoundary;
@end

@implementation SGRQueueView {
    UICollectionView *_list;
    UIView *_listViewport;
    SGRQueueQuickControls *_quick;
    NSString *_quickTrack;
    NSURL *_quickCover;
    UIColor *_quickCoverColour;
    NSString *_forecastTrackUID,*_quickTimerUID,*_quickTimerURI;
    NSDictionary<NSString *,NSString *> *_projectedClocks;
    NSString *_summaryTitle,*_summaryDetail;
    BOOL _sleepQueueActive;
    NSTimeInterval _forecastChecked;
    SGRQueueSleepPlan *_futurePlan;
    NSString *_futureKey,*_dragKey;
    UIView *_futureBoundary;
    UILabel *_futureLabel;
    CAShapeLayer *_futureStroke;
    BOOL _draggingBoundary,_futureCancelled,_futureShuffle;
    BOOL _introPending,_introReady,_introScheduled;
    NSUInteger _introGeneration;
    CAGradientLayer *_fade;
    UILabel *_empty;
    UICollectionViewDiffableDataSource<NSNumber *, NSString *> *_source;
    SGQueueEditor *_editor;
    NSArray<SPTPlayerTrack *> *_played;                       // the last one last
    NSDictionary<NSString *, SPTPlayerTrack *> *_tracks;      // by the list's identifier: the editor's key, or "<" and a place
    NSMutableDictionary<NSString *, SGRQueueSong *> *_songs;  // by address, those Spotify's queue left out
    NSMutableSet<NSString *> *_asked;
    __weak id<SGRQueuePlayer> _observed;
    SGRQueueView *_held;                                      // itself, off screen, until the edits on their way are written
    BOOL _asking, _scrolled;
    BOOL _placing;                                            // the list moves by this view's hand
    SGAutoplay _autoplay;                                     // Spotify's setting as it is shown, unavailable for an episode
    BOOL _autoplaySaveFailed;                                 // a native backend refusal is not a forecast of recommendations
    __weak UISwitch *_switch;
    CGFloat _height;                                          // of all rows, as it was measured last
    CGFloat _next;                                            // where the real heading spacer begins
    CGFloat _spacerHeight, _controlHeight, _headingOffset, _visibleTop;
    BOOL _selecting;
    NSMutableSet<NSString *> *_selectedKeys;
    NSArray *_selectionSnapshot;
    NSString *_selectionUID,*_selectionContext;
    BOOL _selectionShuffle;
    UIStackView *_selectionActions;
    NSArray<UIButton *> *_selectionButtons;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _songs = [NSMutableDictionary dictionary];
    _selectedKeys=[NSMutableSet new];
    _asked = [NSMutableSet set];
    _played = @[];
    __weak SGRQueueView *weakSelf = self;
    _editor = [[SGQueueEditor alloc] initWithPlayer:self changed:^{ [weakSelf changed]; }];

    UICollectionViewCompositionalLayout *layout = [[UICollectionViewCompositionalLayout alloc]
        initWithSectionProvider:^(NSInteger index, id<NSCollectionLayoutEnvironment> environment) { return [weakSelf section:index in:environment]; }];
    _list = [[SGRQueueList alloc] initWithFrame:self.bounds collectionViewLayout:layout];
    _list.backgroundColor = UIColor.clearColor;
    _list.showsVerticalScrollIndicator = NO;
    _list.alwaysBounceVertical = YES;
    _list.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    _list.prefetchingEnabled = NO;   // a row made ahead is not among the visible ones that a late cover or name is put in
    _list.delegate = self;
    ((SGRQueueList*)_list).didLayout=^{SGRQueueView *view=weakSelf;if(view&&!view->_placing){[view updateScrollHeading];[view positionFutureBoundary];}};
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;   // its menu's too, on a phone in light mode
    SGRHideTopEdge(_list);
    [_list addGestureRecognizer:[SGRQueueHold new]];
    self.clipsToBounds=YES;_listViewport=[UIView new];_listViewport.clipsToBounds=YES;[self addSubview:_listViewport];[_listViewport addSubview:_list];
    _quick=[SGRQueueQuickControls new];_quick.hidesTrackHeading=YES;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(quickArtworkChanged:) name:SGRNowPlayingArtworkDidChangeNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(futureWillResign:) name:UIApplicationWillResignActiveNotification object:nil];
    [_quick setTrackTitle:nil artist:nil image:nil];
    _quick.chosen=^(SGRQueueQuickControl control){[weakSelf chooseQuick:control];};
    [self addSubview:_quick];
    [_quick.sleepDragHandle addGestureRecognizer:[[UIPanGestureRecognizer alloc]initWithTarget:self action:@selector(dragSleepBoundary:)]];
    _futureBoundary=[UIView new];_futureBoundary.hidden=YES;
    _futureStroke=[CAShapeLayer layer];_futureStroke.fillColor=UIColor.clearColor.CGColor;_futureStroke.lineDashPattern=@[@5,@4];_futureStroke.lineWidth=1.5;[_futureBoundary.layer addSublayer:_futureStroke];
    _futureLabel=[UILabel new];_futureLabel.textColor=UIColor.whiteColor;_futureLabel.textAlignment=NSTextAlignmentCenter;
    _futureLabel.font=[UIFont preferredFontForTextStyle:UIFontTextStyleCaption1];_futureLabel.adjustsFontSizeToFitWidth=YES;_futureLabel.minimumScaleFactor=.75;_futureLabel.layer.cornerRadius=15;_futureLabel.clipsToBounds=YES;[_futureBoundary addSubview:_futureLabel];
    [_futureBoundary addGestureRecognizer:[[UIPanGestureRecognizer alloc]initWithTarget:self action:@selector(dragSleepBoundary:)]];
    [self addSubview:_futureBoundary];
    // Songs go out of sight under the title and over the progress bar without a line. On this view, not on the list, whose
    // layer moves as it scrolls.
    _fade = [CAGradientLayer layer];
    _fade.colors = @[(id)UIColor.clearColor.CGColor, (id)UIColor.blackColor.CGColor, (id)UIColor.blackColor.CGColor, (id)UIColor.clearColor.CGColor];
    _listViewport.layer.mask = _fade;

    _empty = [UILabel new];
    _empty.text = SGL(@"Nothing plays after this");
    _empty.textColor = SGRSecondary();
    _empty.textAlignment = NSTextAlignmentCenter;
    _empty.numberOfLines = 0;
    _empty.hidden = YES;
    [_listViewport addSubview:_empty];
    [self makeSource];
    [self makeSelectionBar];
    return self;
}

- (void)makeSource {
    __weak SGRQueueView *weakSelf = self;
    UICollectionViewCellRegistration *rows = [UICollectionViewCellRegistration registrationWithCellClass:SGRQueueCell.class
        configurationHandler:^(SGRQueueCell *cell, NSIndexPath *path, NSString *identifier) { [weakSelf fill:cell with:identifier]; }];
    UICollectionViewSupplementaryRegistration *headers = [UICollectionViewSupplementaryRegistration
        registrationWithSupplementaryClass:UICollectionViewListCell.class elementKind:UICollectionElementKindSectionHeader
        configurationHandler:^(UICollectionViewListCell *header, NSString *kind, NSIndexPath *path) { [weakSelf fillHeader:header at:path.section]; }];
    // A different native reuse registration ensures the inert spacer can
    // never transfer accessibility or interaction flags to real headers.
    UICollectionViewSupplementaryRegistration *spacer=[UICollectionViewSupplementaryRegistration
        registrationWithSupplementaryClass:UICollectionReusableView.class elementKind:UICollectionElementKindSectionHeader
        configurationHandler:^(UICollectionReusableView *view,NSString *kind,NSIndexPath *path){
            view.backgroundColor=UIColor.clearColor;view.isAccessibilityElement=NO;
            view.accessibilityElementsHidden=YES;view.userInteractionEnabled=NO;
        }];
    _source = [[UICollectionViewDiffableDataSource alloc] initWithCollectionView:_list cellProvider:^(UICollectionView *list, NSIndexPath *path, id identifier) {
        return [list dequeueConfiguredReusableCellWithRegistration:rows forIndexPath:path item:identifier];
    }];
    UICollectionViewSupplementaryRegistration *footers=[UICollectionViewSupplementaryRegistration
        registrationWithSupplementaryClass:UICollectionViewListCell.class elementKind:UICollectionElementKindSectionFooter
        configurationHandler:^(UICollectionViewListCell *footer,NSString *kind,NSIndexPath *path){[weakSelf fillQueueSummary:footer];}];
    _source.supplementaryViewProvider = ^(UICollectionView *list, NSString *kind, NSIndexPath *path) {
        if([kind isEqualToString:UICollectionElementKindSectionFooter])
            return [list dequeueConfiguredReusableSupplementaryViewWithRegistration:footers forIndexPath:path];
        if([weakSelf partAt:path.section]==kHeading)
            return [list dequeueConfiguredReusableSupplementaryViewWithRegistration:spacer forIndexPath:path];
        return [list dequeueConfiguredReusableSupplementaryViewWithRegistration:headers forIndexPath:path];
    };
    _source.reorderingHandlers.canReorderItemHandler = ^BOOL(NSString *identifier) { SGRQueueView *view=weakSelf;return view&&!view.selecting&&![identifier hasPrefix:@"<"]; };
    _source.reorderingHandlers.didReorderHandler = ^(NSDiffableDataSourceTransaction *transaction) { [weakSelf dropped:transaction]; };
}

- (NSInteger)partAt:(NSInteger)section {
    return [_source sectionIdentifierForIndex:section].integerValue;
}

- (BOOL)summarySection:(NSInteger)index {
    NSArray<NSNumber *> *parts=_source.snapshot.sectionIdentifiers;
    if(index<0||(NSUInteger)index>=parts.count)return NO;
    NSInteger part=parts[index].integerValue;
    if(part<SGQueuePartQueued||part>=SGQueuePartAutoplay)return NO;
    for(NSUInteger i=(NSUInteger)index+1;i<parts.count;i++)if(parts[i].integerValue>=SGQueuePartQueued&&parts[i].integerValue<SGQueuePartAutoplay)return NO;
    return YES;
}
- (void)fillQueueSummary:(UICollectionViewListCell *)footer {
    if([footer.layer.mask.name isEqualToString:@"vitrine.queue.supplementary.occlusion"]){footer.layer.mask=nil;footer.accessibilityElementsHidden=NO;}
    UIListContentConfiguration *content=UIListContentConfiguration.subtitleCellConfiguration;
    content.text=_summaryTitle?:SGL(@"Queue");
    content.secondaryText=_summaryDetail?:SGL(@"Duration unavailable");
    content.textProperties.font=SGRFont(UIFontTextStyleHeadline,UIFontWeightSemibold,UIContentSizeCategoryAccessibilityLarge);
    content.textProperties.color=SGRPrimary();content.textProperties.numberOfLines=0;
    content.secondaryTextProperties.font=SGRFont(UIFontTextStyleCaption1,UIFontWeightRegular,UIContentSizeCategoryAccessibilityLarge);
    content.secondaryTextProperties.color=SGRSecondary();content.secondaryTextProperties.numberOfLines=0;
    content.image=[UIImage systemImageNamed:_sleepQueueActive?@"moon.fill":@"infinity" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:24 weight:UIImageSymbolWeightMedium]];
    content.imageProperties.tintColor=[_quick sleepBoundaryColor];
    content.imageProperties.maximumSize=CGSizeMake(27,27);content.imageToTextPadding=10;
    content.textToSecondaryTextVerticalPadding=5;
    content.directionalLayoutMargins=NSDirectionalEdgeInsetsMake(15,_margin+12,15,_margin+12);
    footer.contentConfiguration=content;
    UIBackgroundConfiguration *background=UIBackgroundConfiguration.clearConfiguration;
    background.backgroundColor=[UIColor colorWithWhite:1 alpha:.065];
    background.cornerRadius=16;background.backgroundInsets=NSDirectionalEdgeInsetsMake(3,_margin,3,_margin);
    footer.backgroundConfiguration=background;footer.accessibilityTraits=UIAccessibilityTraitStaticText;
}
- (void)refreshQueueSummary {
    for(NSIndexPath *path in [_list indexPathsForVisibleSupplementaryElementsOfKind:UICollectionElementKindSectionFooter]){
        UICollectionViewListCell *footer=(id)[_list supplementaryViewForElementKind:UICollectionElementKindSectionFooter atIndexPath:path];
        if(footer)[self fillQueueSummary:footer];
    }
    [self updateScrollHeading];
}
- (NSCollectionLayoutSection *)section:(NSInteger)index in:(id<NSCollectionLayoutEnvironment>)environment {
    if([self partAt:index]==kHeading)return SGRQueueHeadingSpacer(_spacerHeight);
    UICollectionLayoutListConfiguration *list = [[UICollectionLayoutListConfiguration alloc] initWithAppearance:UICollectionLayoutListAppearancePlain];
    list.backgroundColor = UIColor.clearColor;
    list.showsSeparators = NO;
    list.headerMode = UICollectionLayoutListHeaderModeSupplementary;
    if([self summarySection:index])list.footerMode=UICollectionLayoutListFooterModeSupplementary;
    list.headerTopPadding = 0;
    if ([self partAt:index] != kPlayed) {
        __weak SGRQueueView *weakSelf = self;
        list.trailingSwipeActionsConfigurationProvider = ^UISwipeActionsConfiguration *(NSIndexPath *path) { return [weakSelf swipeAt:path]; };
    }
    NSCollectionLayoutSection *section = [NSCollectionLayoutSection sectionWithListConfiguration:list layoutEnvironment:environment];
    // Only the context heading stays while its own section scrolls; the other
    // sections keep their original native behavior.
    for(NSCollectionLayoutBoundarySupplementaryItem *item in section.boundarySupplementaryItems)item.pinToVisibleBounds=NO;
    if([self partAt:index]==SGQueuePartComing)SGRQueuePinContinueHeader(section);
    section.contentInsets = NSDirectionalEdgeInsetsMake(0, 0, 12, 0);
    return section;
}

#pragma mark rows

- (NSURL *)coverOf:(SPTPlayerTrack *)track {
    return SGTrackPicture(track.metadata, YES) ?: _songs[SGURIString(track.URI) ?: @""].cover;
}

- (void)fill:(SGRQueueCell *)cell with:(NSString *)identifier {
    cell.identifier = identifier;
    cell.contentView.alpha=!_selecting&&[self beyondSleep:identifier]?.43:1;
    SPTPlayerTrack *track = _tracks[identifier];
    SGRQueueSong *song = _songs[SGURIString(track.URI) ?: @""];
    NSString *by = track.artistName.length ? track.artistName : isEpisode(SGURIString(track.URI)) ? track.metadata[@"album_title"] : nil;
    BOOL played = [identifier hasPrefix:@"<"];
    BOOL large = UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory);
    UIListContentConfiguration *content = UIListContentConfiguration.subtitleCellConfiguration;
    content.text = track.trackTitle.length ? track.trackTitle : song.title ?: @" ";   // a row keeps its height until the name is there
    content.secondaryText = by.length ? by : song.artist ?: @" ";
    content.textProperties.font = SGRFont(UIFontTextStyleBody, UIFontWeightRegular, UIContentSizeCategoryAccessibilityExtraLarge);
    content.textProperties.color = played ? SGRSecondary() : SGRPrimary();
    content.textProperties.numberOfLines = large ? 3 : 1;
    content.secondaryTextProperties.font = SGRFont(UIFontTextStyleSubheadline, UIFontWeightRegular, UIContentSizeCategoryAccessibilityExtraLarge);
    content.secondaryTextProperties.color = SGRSecondary();
    content.secondaryTextProperties.numberOfLines = large ? 2 : 1;
    content.textToSecondaryTextVerticalPadding = 1;
    content.imageToTextPadding = 12;
    content.imageProperties.maximumSize = content.imageProperties.reservedLayoutSize = CGSizeMake(kCover, kCover);
    content.imageProperties.cornerRadius = SGRRadiusThumb;
    CGFloat leading=_selecting&&!played?fmax(0,_margin-16):_margin;
    content.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(kRowPadding, leading, kRowPadding, 8);
    // Text that large has the row to itself.
    content.image = large ? nil : SGNoSongCover();
    NSURL *address = large ? nil : [self coverOf:track];
    __block BOOL now = YES;
    __weak SGRQueueView *weakSelf = self;
    if (address) SGSongCover(address, ^(UIImage *cover) {
        if (now) content.image = cover;
        else [weakSelf again:address];
    });
    now = NO;
    cell.contentConfiguration = content;
    cell.configurationUpdateHandler = ^(UICollectionViewCell *shown, UICellConfigurationState *state) {
        UIBackgroundConfiguration *ground = UIBackgroundConfiguration.clearConfiguration;
        if (state.isHighlighted || state.cellDragState != UICellConfigurationDragStateNone || state.isSwiped) ground.backgroundColor = [UIColor colorWithWhite:1 alpha:0.1];
        shown.backgroundConfiguration = ground;
    };
    cell.accessibilityTraits=(cell.accessibilityTraits&~UIAccessibilityTraitSelected)|UIAccessibilityTraitButton;
    if(_selecting&&[_selectedKeys containsObject:identifier])cell.accessibilityTraits|=UIAccessibilityTraitSelected;
    cell.actions = ^{ return [weakSelf spokenFor:identifier] ?: @[]; };
    cell.accessibilityValue=nil;
    if (played) {
        cell.accessories = @[];
        return;
    }
    NSMutableArray *accessories=[NSMutableArray array];
    if(_selecting){
        if([self selectionKey:identifier]){
            BOOL selected=[_selectedKeys containsObject:identifier];
            UIView *circle=[[UIView alloc]initWithFrame:CGRectMake(0,0,24,24)];
            circle.layer.cornerRadius=12;circle.layer.borderWidth=selected?0:1.5;
            circle.layer.borderColor=[UIColor colorWithWhite:1 alpha:.45].CGColor;
            circle.backgroundColor=selected?[self selectionColor]:UIColor.clearColor;
            circle.isAccessibilityElement=NO;
            if(selected){
                UIImage *glyph=[UIImage systemImageNamed:@"checkmark" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightSemibold]];
                UIImageView *tick=[[UIImageView alloc]initWithImage:[glyph imageWithTintColor:UIColor.whiteColor renderingMode:UIImageRenderingModeAlwaysOriginal]];
                tick.frame=circle.bounds;tick.contentMode=UIViewContentModeCenter;tick.isAccessibilityElement=NO;[circle addSubview:tick];
            }
            UICellAccessoryCustomView *check=[[UICellAccessoryCustomView alloc]initWithCustomView:circle placement:UICellAccessoryPlacementLeading];
            check.maintainsFixedSize=YES;check.reservedLayoutWidth=26;[accessories addObject:check];
        }
    }
    UICellAccessoryReorder *handle = [UICellAccessoryReorder new];
    handle.displayedState = UICellAccessoryDisplayedAlways;
    handle.showsVerticalSeparator = NO;
    handle.tintColor = SGRTertiary();
    NSString *time=large?nil:(!_selecting&&_sleepQueueActive)?_projectedClocks[identifier]:SGRQueueTimeLabel(track.metadata[@"duration"]);
    if(time.length){
        UILabel *label=[UILabel new];label.font=[UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightRegular];
        label.textColor=SGRSecondary();label.text=time;[label sizeToFit];label.isAccessibilityElement=NO;
        UICellAccessoryCustomView *duration=[[UICellAccessoryCustomView alloc]initWithCustomView:label placement:UICellAccessoryPlacementTrailing];
        duration.maintainsFixedSize=YES;duration.reservedLayoutWidth=label.bounds.size.width+8+(_selecting?32:0);
        [accessories addObject:duration];cell.accessibilityValue=time;
    }
    if(!_selecting)[accessories addObject:handle];
    cell.accessories=accessories;
}

// The menu's actions, and the handle's two.
- (NSArray<UIAccessibilityCustomAction *> *)spokenFor:(NSString *)identifier {
    __weak SGRQueueView *weakSelf = self;
    if(_selecting){
        if(![self selectionKey:identifier])return @[];
        return @[[[UIAccessibilityCustomAction alloc]initWithName:SGL([_selectedKeys containsObject:identifier]?@"Deselect":@"Select") actionHandler:^BOOL(UIAccessibilityCustomAction *action){return [weakSelf toggleSelection:identifier];}]];
    }
    NSMutableArray<UIAccessibilityCustomAction *> *spoken = [NSMutableArray array];
    NSString *(^now)(void) = [self keyLater:identifier];
    if (![identifier hasPrefix:@"<"]) [spoken addObjectsFromArray:@[
        [[UIAccessibilityCustomAction alloc] initWithName:SGL(@"Move up") actionHandler:^BOOL(UIAccessibilityCustomAction *action) { return [weakSelf step:now() by:-1]; }],
        [[UIAccessibilityCustomAction alloc] initWithName:SGL(@"Move down") actionHandler:^BOOL(UIAccessibilityCustomAction *action) { return [weakSelf step:now() by:1]; }],
    ]];
    if([self canPlanFuture:identifier]){
        [spoken addObject:[[UIAccessibilityCustomAction alloc]initWithName:SGL(@"Pause after this track") actionHandler:^BOOL(UIAccessibilityCustomAction *action){return [weakSelf armFuture:now()];}]];
    }
    for (NSArray<UIAction *> *group in [self menuFor:identifier]) for (UIAction *item in group)
        [spoken addObject:[[UIAccessibilityCustomAction alloc] initWithName:item.title image:item.image actionHandler:^BOOL(UIAccessibilityCustomAction *action) {
            [item performWithSender:nil target:nil];
            return YES;
        }]];
    return spoken;
}

// Fills the rows on screen that show the picture at `cover`, or all of them once songs are named. Not through the source,
// where a new snapshot would drop a row that is under the finger.
- (void)again:(NSURL *)cover {
    for (SGRQueueCell *cell in _list.visibleCells) {
        SPTPlayerTrack *track = _tracks[cell.identifier ?: @""];
        if (track && (!cover || [[self coverOf:track] isEqual:cover])) [self fill:cell with:cell.identifier];
    }
}

- (NSString *)titleOf:(NSInteger)part {
    if (part == kPlayed) return SGL(@"Recently played");
    if (part == SGQueuePartQueued) return SGL(@"Queued");
    return part == SGQueuePartAutoplay ? SGL(@"Autoplay") : SGL(@"Continue playing");
}

- (void)fillHeader:(UICollectionViewListCell *)header at:(NSInteger)section {
    if([header.layer.mask.name isEqualToString:@"vitrine.queue.supplementary.occlusion"]){header.layer.mask=nil;header.accessibilityElementsHidden=NO;}
    NSInteger part = [self partAt:section];
    BOOL large = UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory);
    UIListContentConfiguration *content = UIListContentConfiguration.plainHeaderConfiguration;
    content.text = [self titleOf:part];
    content.textProperties.font = SGRFont(UIFontTextStyleTitle3, UIFontWeightSemibold, UIContentSizeCategoryAccessibilityLarge);
    content.textProperties.color = SGRPrimary();
    content.textProperties.numberOfLines = large ? 2 : 1;
    id name = part == SGQueuePartComing ? SGPlayerState().contextMetadata[@"context_description"] : nil;
    if ([name isKindOfClass:NSString.class] && [name length]) content.secondaryText = [NSString stringWithFormat:SGL(@"From %@"), name];
    content.secondaryTextProperties.font = SGRFont(UIFontTextStyleSubheadline, UIFontWeightRegular, UIContentSizeCategoryAccessibilityLarge);
    content.secondaryTextProperties.color = SGRSecondary();
    content.secondaryTextProperties.numberOfLines = large ? 2 : 1;
    content.textToSecondaryTextVerticalPadding = 1;
    content.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(12, _margin, 6, _margin);
    header.contentConfiguration = content;
    header.backgroundConfiguration = UIBackgroundConfiguration.clearConfiguration;
    header.accessibilityTraits = UIAccessibilityTraitHeader;
    __weak SGRQueueView *weakSelf = self;
    if([self selectionHeader:section]){
        UIButtonConfiguration *style=UIButtonConfiguration.plainButtonConfiguration;
        style.title=SGL(_selecting?@"Done":@"Select");style.baseForegroundColor=[self selectionColor];
        UIButton *select=[UIButton buttonWithConfiguration:style primaryAction:[UIAction actionWithHandler:^(UIAction *action){
            SGRQueueView *queue=weakSelf;if(queue.selecting)[queue endSelection];else [queue beginSelection];
        }]];
        select.enabled=_selecting||[self canBeginSelection];select.accessibilityIdentifier=@"queue.selection.toggle";
        UIView *trailing=select;
        if(part==SGQueuePartQueued&&!_selecting){
            UIButtonConfiguration *clearStyle=UIButtonConfiguration.plainButtonConfiguration;clearStyle.title=SGL(@"Clear queue");clearStyle.baseForegroundColor=SGRSecondary();
            UIButton *clear=[UIButton buttonWithConfiguration:clearStyle primaryAction:[UIAction actionWithHandler:^(UIAction *action){[weakSelf clear];}]];
            UIStackView *stack=[[UIStackView alloc]initWithArrangedSubviews:@[clear,select]];stack.axis=UILayoutConstraintAxisHorizontal;stack.spacing=0;trailing=stack;
        }
        if([trailing isKindOfClass:UIStackView.class])trailing.frame=(CGRect){CGPointZero,[trailing systemLayoutSizeFittingSize:UILayoutFittingCompressedSize]};
        else [trailing sizeToFit];
        UICellAccessoryCustomView *button=[[UICellAccessoryCustomView alloc]initWithCustomView:trailing placement:UICellAccessoryPlacementTrailing];
        button.maintainsFixedSize=YES;button.reservedLayoutWidth=trailing.bounds.size.width;header.accessories=@[button];return;
    }
    if (part == SGQueuePartAutoplay && _autoplay != SGAutoplayUnavailable) {
        SGRQueueSwitch *end = [SGRQueueSwitch new];
        end.control.on = _autoplay == SGAutoplayOn;
        end.control.enabled = [self autoplayActionAllowed:_autoplay];
        [end.control addAction:[UIAction actionWithHandler:^(UIAction *action) { [weakSelf setAutoplay:((UISwitch *)action.sender).on]; }]
              forControlEvents:UIControlEventValueChanged];
        [end sizeToFit];
        _switch = end.control;
        UICellAccessoryCustomView *trailing = [[UICellAccessoryCustomView alloc] initWithCustomView:end placement:UICellAccessoryPlacementTrailing];
        trailing.maintainsFixedSize = YES;
        trailing.reservedLayoutWidth = end.bounds.size.width;   // without it UIKit centers the switch where a glyph would stand
        header.accessories = @[trailing];
        return;
    }
    if (part != SGQueuePartQueued) { header.accessories = @[]; return; }
    UIButtonConfiguration *look = UIButtonConfiguration.plainButtonConfiguration;
    look.attributedTitle = [[NSAttributedString alloc] initWithString:SGL(@"Clear queue") attributes:@{
        NSFontAttributeName: SGRFont(UIFontTextStyleSubheadline, UIFontWeightRegular, UIContentSizeCategoryAccessibilityLarge)}];
    look.baseForegroundColor = SGRSecondary();
    look.contentInsets = NSDirectionalEdgeInsetsMake(15, 12, 9, 0);   // on the title's line, whose margins are 12 and 6
    UIButton *clear = [UIButton buttonWithConfiguration:look primaryAction:[UIAction actionWithHandler:^(UIAction *action) { [weakSelf clear]; }]];
    UICellAccessoryCustomView *trailing = [[UICellAccessoryCustomView alloc] initWithCustomView:clear placement:UICellAccessoryPlacementTrailing];
    header.accessories = @[trailing];
}

// The header that names the album or playlist, which can change while its section stays.
- (void)nameContext { [self fillHeaderOf:SGQueuePartComing]; }

- (void)fillHeaderOf:(NSInteger)part {
    for (NSIndexPath *path in [_list indexPathsForVisibleSupplementaryElementsOfKind:UICollectionElementKindSectionHeader]) {
        if ([self partAt:path.section] != part) continue;
        [self fillHeader:(UICollectionViewListCell *)[_list supplementaryViewForElementKind:UICollectionElementKindSectionHeader atIndexPath:path] at:path.section];
    }
    [self updateScrollHeading];
}

// Only add commands where the unmodified capability report is usable. If an account
// presentation override is enabled, do not treat its altered restriction list as authorization.
- (SGRQueueQuickState)quickState {
    SGRQueueQuickInput input={0};
    SPTPlayerState *state=SGPlayerState();SPTPlayerOptions *options=state.options;SPTPlayerRestrictions *restrictions=state.restrictions;
    id<SPTPlayer> player=SGPlayer();
    NSString *uri=SGURIString(state.track.URI);
    BOOL music=[uri hasPrefix:@"spotify:track:"]||[uri hasPrefix:@"spotify:local:"];
    input.trusted=sgQueueTrustedAtLoad&&music&&options&&restrictions&&!SGRPlayerQueueTaken()&&!SGHidden(SGKeyFakePremium);
    input.transportReported=music&&options&&SGRPlayerQueueFits();
    input.shuffleOn=options.shufflingContext;input.repeatTrack=options.repeatingTrack;input.repeatContext=options.repeatingContext;
    NSSet *shuffle=restrictions.disallowTogglingShuffleReasons,*context=restrictions.disallowTogglingRepeatContextReasons,*track=restrictions.disallowTogglingRepeatTrackReasons;
    input.shuffleAllowed=[shuffle isKindOfClass:NSSet.class]&&!shuffle.count&&[(id)player respondsToSelector:@selector(setShufflingContext:)];
    input.repeatAllowed=[context isKindOfClass:NSSet.class]&&[track isKindOfClass:NSSet.class]&&!context.count&&!track.count&&[(id)player respondsToSelector:@selector(setRepeatingContext:)]&&[(id)player respondsToSelector:@selector(setRepeatingTrack:)];
    SGTransitionSettings settings;
    input.mixKnown=input.transportReported&&SGTransitionSettingsKept(&settings);
    input.mixConfigured=input.mixKnown&&settings.automix;
    SGAutoplay autoplay=[self autoplayHere];
    input.autoplayKnown=autoplay!=SGAutoplayUnavailable;input.autoplayOn=autoplay==SGAutoplayOn;
    input.autoplayActionAllowed=[self autoplayActionAllowed:autoplay];
    SGSleepTimerMode timer=SGSleepTimerCurrentMode();
    SPTSleepTimer *native=[state respondsToSelector:@selector(sleepTimer)]?state.sleepTimer:nil;
    input.nativeTimer=[native respondsToSelector:@selector(type)]&&native.type>0;
    input.ownTimer=timer!=SGSleepTimerOff;input.ownEndOfTrack=timer==SGSleepTimerEndOfTrack;
    input.currentTrack=state.track!=nil;input.validDuration=isfinite(state.duration)&&state.duration>0;
    return SGRQueueQuickStateFor(input);
}

- (void)refreshQuickAccent {
    // The existing player artwork bridge retains the previous image during
    // a track change; accept its cached ink only for the current URI.
    NSString *uri=SGURIString(SGPlayerState().track.URI),*artURI=nil;
    UIImage *art=uri.length?SGRNowPlayingArtwork(&artURI,NULL):nil;
    UIColor *ink=art&&[uri isEqualToString:artURI]?(SGRQueueArtworkAccent(art)?:SGRPlayerImageInk(art)):nil;
    UIColor *accent=ink?:_quickCoverColour;
    if(!((_quick.accent==accent)||[_quick.accent isEqual:accent])){_quick.accent=accent;[self refreshQueueSummary];}
}
- (void)quickArtworkChanged:(NSNotification *)note {
    if(self.window)[self refreshQuickAccent];
}
// Only unique music occurrences with real UIDs and distinct URIs; hidden
// entries before the target, repeated rounds and incomplete lists are refused.
static NSString *sleepOccurrence(SPTPlayerTrack *track){
    NSString *uid=track.UID,*uri=SGURIString(track.URI);
    if(!uid.length||!([uri hasPrefix:@"spotify:track:"]||[uri hasPrefix:@"spotify:local:"]))return nil;
    return [NSString stringWithFormat:@"%lu:%@%@",(unsigned long)uid.length,uid,uri];
}
static NSArray<NSString*> *sleepSequence(SPTPlayerTrack *current,NSArray<SGQueueEntry*> *entries){
    NSString *first=sleepOccurrence(current),*uri=SGURIString(current.URI);
    if(!first||!entries)return nil;
    NSMutableSet *uids=[NSMutableSet setWithObject:current.UID],*uris=[NSMutableSet setWithObject:uri];
    NSMutableArray *tokens=[NSMutableArray arrayWithObject:first];
    BOOL boundary=NO;
    for(SGQueueEntry *entry in entries){
        if(entry.part!=SGQueuePartQueued&&entry.part!=SGQueuePartComing){boundary=YES;continue;}
        SPTPlayerTrack *track=entry.track;NSString *token=sleepOccurrence(track),*address=SGURIString(track.URI);
        if(boundary||!token||[uids containsObject:track.UID]||[uris containsObject:address])return nil;
        [uids addObject:track.UID];[uris addObject:address];[tokens addObject:token];
    }
    return tokens;
}
static NSArray<SGQueueEntry*> *sleepReportedEntries(id future){
    if(![future isKindOfClass:NSArray.class])return nil;
    for(id track in (NSArray *)future){
        if(![track respondsToSelector:@selector(UID)]||![track respondsToSelector:@selector(URI)]||
           ![track respondsToSelector:@selector(provider)]||![track respondsToSelector:@selector(metadata)])return nil;
    }
    return SGQueueEntries(future);
}
- (BOOL)futureTransportEligible:(SPTPlayerState *)state {
    SPTSleepTimer *native=[state respondsToSelector:@selector(sleepTimer)]?state.sleepTimer:nil;
    double speed=[state respondsToSelector:@selector(playbackSpeed)]?state.playbackSpeed:1;
    // Only the reported position at its own timestamp counts for completion,
    // never state.position extrapolated from an older report.
    NSDate *timestamp=[state respondsToSelector:@selector(timestamp)]?state.timestamp:nil;
    BOOL fresh=[timestamp isKindOfClass:NSDate.class]&&fabs(timestamp.timeIntervalSinceNow)<=2&&[state respondsToSelector:@selector(positionAsOfTimestamp)];
    return self.window&&UIApplication.sharedApplication.applicationState==UIApplicationStateActive&&fresh&&SGRPlayerQueueFits()&&sgQueueTrustedAtLoad&&!SGHidden(SGKeyFakePremium)&&!_editor.busy&&
        state.options&&state.isPlaying&&!state.isPaused&&!state.isLoading&&!state.options.repeatingTrack&&!state.options.repeatingContext&&
        isfinite(speed)&&fabs(speed-1)<.01&&SGURIString(state.contextURI).length&&
        !([native respondsToSelector:@selector(type)]&&native.type>0);
}
- (NSArray<NSString*> *)verifiedSleepSequence:(SPTPlayerState *)state {
    if(![self futureTransportEligible:state]||!state.track.UID.length||![_forecastTrackUID isEqualToString:state.track.UID]||![state.future isKindOfClass:NSArray.class])return nil;
    NSArray *reported=sleepSequence(state.track,sleepReportedEntries(state.future));
    NSArray *queue=sleepSequence(state.track,_editor.entries);
    return reported.count&&[reported isEqualToArray:queue]?reported:nil;
}
- (BOOL)ownsCurrentSleep:(SPTPlayerState *)state {
    return SGSleepTimerCurrentMode()==SGSleepTimerEndOfTrack&&_quickTimerUID.length&&[_quickTimerUID isEqualToString:state.track.UID]&&[_quickTimerURI isEqualToString:SGURIString(state.track.URI)];
}
- (BOOL)canPlanFuture:(NSString *)key {
    SPTPlayerState *state=SGPlayerState();
    if(!_futurePlan&&![self ownsCurrentSleep:state])return NO;
    NSArray *sequence=[self verifiedSleepSequence:state];
    if(sequence.count<2)return NO;
    BOOL known=YES;
    for(SGQueueEntry *entry in _editor.entries){
        if(entry.part!=SGQueuePartQueued&&entry.part!=SGQueuePartComing)break;
        if(SGRQueueDurationSeconds(entry.track.metadata[@"duration"])<0)known=NO;
        if([entry.key isEqualToString:key])return known&&[sequence containsObject:sleepOccurrence(entry.track)?:@""];
    }
    return NO;
}
- (BOOL)canDragSleep {
    SPTPlayerState *state=SGPlayerState();
    if(!_futurePlan&&![self ownsCurrentSleep:state])return NO;
    if([self verifiedSleepSequence:state].count<2)return NO;
    for(SGQueueEntry *entry in _editor.entries){
        if(entry.part!=SGQueuePartQueued&&entry.part!=SGQueuePartComing)break;
        return SGRQueueDurationSeconds(entry.track.metadata[@"duration"])>=0;
    }
    return NO;
}
- (BOOL)beyondSleep:(NSString *)key {
    if(!_sleepQueueActive||[key hasPrefix:@"<"])return NO;
    if(!_futurePlan)return YES;
    BOOL beyond=NO;
    for(SGQueueEntry *entry in _editor.entries){
        if([entry.key isEqualToString:key])return beyond;
        if([entry.key isEqualToString:_futureKey])beyond=YES;
    }
    return NO;
}
- (void)futureWillResign:(NSNotification *)note { [self cancelFuture:YES]; }
- (void)cancelFuture:(BOOL)invalid {
    if(!_futurePlan)return;
    _futurePlan=nil;_futureKey=nil;_dragKey=nil;_draggingBoundary=NO;_futureBoundary.hidden=YES;_futureCancelled=invalid;
    [self refreshQuick];[self setNeedsLayout];
}
- (BOOL)armFuture:(NSString *)key {
    if(![self canPlanFuture:key])return NO;
    SPTPlayerState *state=SGPlayerState();
    SPTPlayerTrack *target=nil;
    for(SGQueueEntry *entry in _editor.entries)if([entry.key isEqual:key]){target=entry.track;break;}
    NSArray *sequence=[self verifiedSleepSequence:state];
    SGRQueueSleepPlan *plan=[[SGRQueueSleepPlan alloc]initWithSequence:sequence context:SGURIString(state.contextURI) target:sleepOccurrence(target) position:state.positionAsOfTimestamp duration:state.duration tick:CACurrentMediaTime()];
    if(!plan)return NO;
    if([self ownsCurrentSleep:state])SGSetSleepTimer(SGSleepTimerOff,0); // moving the user's own current boundary
    else if(SGSleepTimerCurrentMode()!=SGSleepTimerOff)return NO;
    _futurePlan=plan;_futureKey=[key copy];_futureCancelled=NO;_futureShuffle=state.options.shufflingContext;_quickTimerUID=nil;_quickTimerURI=nil;
    [self refreshQuick];[self again:nil];[self setNeedsLayout];return YES;
}
- (void)observeFuture:(SPTPlayerState *)state {
    if(!_futurePlan)return;
    BOOL eligible=[self futureTransportEligible:state]&&state.options.shufflingContext==_futureShuffle&&SGSleepTimerCurrentMode()==SGSleepTimerOff&&[state.future isKindOfClass:NSArray.class];
    NSArray *sequence=eligible?sleepSequence(state.track,sleepReportedEntries(state.future)):nil;
    if(eligible&&[_forecastTrackUID isEqualToString:state.track.UID]&&![sequence isEqualToArray:sleepSequence(state.track,_editor.entries)])eligible=NO;
    SGRQueueSleepDecision decision=[_futurePlan observeSequence:sequence context:SGURIString(state.contextURI) position:state.positionAsOfTimestamp duration:state.duration tick:CACurrentMediaTime() eligible:eligible];
    if(decision==SGRQueueSleepCancelled){[self cancelFuture:YES];return;}
    if(decision==SGRQueueSleepReady&&[self verifiedSleepSequence:state].count&&[sleepOccurrence(state.track) isEqualToString:_futurePlan.target]){
        // Only now is the selected occurrence actually the current track.
        // Hand off to the existing timer; never issue a speculative pause.
        _futurePlan=nil;_futureKey=nil;_futureBoundary.hidden=YES;
        _quickTimerUID=[state.track.UID copy];_quickTimerURI=[SGURIString(state.track.URI) copy];
        SGSetSleepTimer(SGSleepTimerEndOfTrack,0);[self refreshQuick];[self again:nil];
    }
}
- (void)positionFutureBoundary {
    NSString *key=_draggingBoundary?_dragKey:_futureKey;
    NSIndexPath *path=key.length?[_source indexPathForItemIdentifier:key]:nil;
    UICollectionViewLayoutAttributes *attributes=path?[_list layoutAttributesForItemAtIndexPath:path]:nil;
    if(!attributes){_futureBoundary.hidden=YES;return;}
    CGRect row=[_list convertRect:attributes.frame toView:self];
    CGFloat y=CGRectGetMaxY(row);
    if(y<fmax(CGRectGetMinY(_listViewport.frame),_visibleTop)+16||y>CGRectGetMaxY(_listViewport.frame)-16){_futureBoundary.hidden=YES;return;}
    _futureBoundary.hidden=NO;_futureBoundary.frame=CGRectMake(_margin,y-15,MAX(1,self.bounds.size.width-2*_margin),30);
    CGFloat width=_futureBoundary.bounds.size.width;
    _futureStroke.frame=_futureBoundary.bounds;UIBezierPath *line=[UIBezierPath bezierPath];[line moveToPoint:CGPointMake(0,15)];[line addLineToPoint:CGPointMake(width,15)];_futureStroke.path=line.CGPath;
    UIColor *colour=[_quick sleepBoundaryColor];
    _futureStroke.strokeColor=colour.CGColor;_futureLabel.backgroundColor=[colour colorWithAlphaComponent:.85];
    SPTPlayerTrack *track=_tracks[key];
    NSString *title=track.trackTitle.length?track.trackTitle:SGL(@"Selected track");
    NSString *clock=_projectedClocks[key];
    _futureLabel.text=clock.length?[NSString stringWithFormat:SGL(@"Pause after %@ · %@"),title,clock]:[NSString stringWithFormat:SGL(@"Pause after %@"),title];
    CGFloat pill=MIN(width,MAX(185,width*.85));_futureLabel.frame=CGRectMake((width-pill)/2,0,pill,30);
    _futureLabel.accessibilityLabel=_futureLabel.text;_futureLabel.accessibilityHint=SGL(@"Drag the line to choose when to stop");
}
- (void)dragSleepBoundary:(UIPanGestureRecognizer *)gesture {
    if(gesture.state==UIGestureRecognizerStateBegan){_draggingBoundary=[self canDragSleep];_dragKey=_futureKey;}
    if(!_draggingBoundary)return;
    if(gesture.state==UIGestureRecognizerStateBegan||gesture.state==UIGestureRecognizerStateChanged){
        CGPoint point=[gesture locationInView:_list];NSString *best=nil;CGFloat distance=CGFLOAT_MAX;
        if(!CGRectContainsPoint(_list.bounds,point)){_dragKey=nil;[self positionFutureBoundary];return;}
        for(NSIndexPath *path in _list.indexPathsForVisibleItems){
            NSString *key=[_source itemIdentifierForIndexPath:path];
            if(![self canPlanFuture:key])continue;
            UICollectionViewLayoutAttributes *a=[_list layoutAttributesForItemAtIndexPath:path];
            CGFloat d=fabs(CGRectGetMaxY(a.frame)-point.y);
            if(d<distance){distance=d;best=key;}
        }
        if(best)_dragKey=best;[self positionFutureBoundary];
    }
    if(gesture.state==UIGestureRecognizerStateEnded){
        NSString *chosen=CGRectContainsPoint(_list.bounds,[gesture locationInView:_list])?_dragKey:nil;
        _draggingBoundary=NO;_dragKey=nil;if(chosen)[self armFuture:chosen];[self positionFutureBoundary];
    }else if(gesture.state==UIGestureRecognizerStateCancelled||gesture.state==UIGestureRecognizerStateFailed){
        _draggingBoundary=NO;_dragKey=nil;[self positionFutureBoundary];
    }
}
static NSString *queueClock(NSDate *date){
    if(!date)return nil;
    static NSDateFormatter *formatter;
    static dispatch_once_t once;
    dispatch_once(&once,^{formatter=[NSDateFormatter new];formatter.locale=NSLocale.autoupdatingCurrentLocale;formatter.timeZone=NSTimeZone.localTimeZone;formatter.dateStyle=NSDateFormatterNoStyle;formatter.timeStyle=NSDateFormatterShortStyle;});
    return [formatter stringFromDate:date];
}
static NSString *queueDuration(NSTimeInterval seconds){
    NSDateComponentsFormatter *formatter=[NSDateComponentsFormatter new];formatter.unitsStyle=NSDateComponentsFormatterUnitsStyleShort;
    formatter.allowedUnits=NSCalendarUnitMinute;formatter.maximumUnitCount=1;
    return [formatter stringFromTimeInterval:seconds]?:@"—";
}
- (void)refreshQueueForecast {
    SPTPlayerState *state=SGPlayerState();NSString *uri=SGURIString(state.track.URI),*uid=state.track.UID;
    NSDate *now=NSDate.date;
    BOOL known=uid.length&&[_forecastTrackUID isEqualToString:uid]&&!_editor.busy&&SGRPlayerQueueFits();
    double left=SGSleepTimerTrackLeft(state);
    double speed=[state respondsToSelector:@selector(playbackSpeed)]?state.playbackSpeed:1;
    BOOL running=state.isPlaying&&!state.isPaused;
    BOOL project=known&&state.options&&(running||state.isPaused)&&!state.isLoading&&
        !state.options.repeatingTrack&&!state.options.repeatingContext&&isfinite(speed)&&fabs(speed-1)<.01&&left>=0;
    NSMutableArray *keys=[NSMutableArray array],*durations=[NSMutableArray array];
    BOOL recommendationsReported=NO;
    if(known)for(SGQueueEntry *entry in _editor.entries){
        if(entry.part==SGQueuePartAutoplay)recommendationsReported=YES;
        // Count only the finite queue the listener can finish, never
        // autoplay's potentially unbounded suggestions or hidden delimiters.
        if(entry.part!=SGQueuePartQueued&&entry.part!=SGQueuePartComing)continue;
        [keys addObject:entry.key];[durations addObject:entry.track.metadata[@"duration"]?:NSNull.null];
    }
    NSTimeInterval total=known?SGRQueueRemainingSeconds(durations):-1;
    BOOL currentSleep=SGSleepTimerCurrentMode()==SGSleepTimerEndOfTrack;
    BOOL sleep=currentSleep||_futurePlan!=nil;
    NSMutableDictionary *clocks=[NSMutableDictionary dictionary];
    if(sleep){
        NSArray *ends=SGRQueueProjectedEnds(durations,left,now,project);
        [keys enumerateObjectsUsingBlock:^(NSString *key,NSUInteger i,BOOL *stop){
            if([ends[i] isKindOfClass:NSDate.class])clocks[key]=queueClock(ends[i]);
        }];
    }
    NSDate *finish=project&&total>=0?[now dateByAddingTimeInterval:left+total]:nil;
    NSString *clock=queueClock(finish);
    SGRQueueQuickState quick=[self quickState];
    NSString *title=SGRQueueForecastTitle(quick,_futurePlan!=nil,currentSleep,_autoplaySaveFailed,recommendationsReported,clock);
    NSString *detail=known?[NSString stringWithFormat:SGL(@"%lu tracks"),(unsigned long)keys.count]:SGL(@"Queue estimate unavailable");
    if(known)detail=[NSString stringWithFormat:@"%@ · %@",detail,total>=0?queueDuration(total):SGL(@"Duration unavailable")];
    if(clock)detail=[NSString stringWithFormat:@"%@ · %@",detail,[NSString stringWithFormat:sleep||!running?SGL(@"If continued: %@"):SGL(@"Until %@"),clock]];
    else if(known)detail=[NSString stringWithFormat:@"%@ · %@",detail,SGL(@"Finish time unavailable")];
    if(quick.autoplayKnown&&quick.active[SGRQueueQuickInfinity]&&!recommendationsReported&&!sleep&&!_autoplaySaveFailed&&quick.repeat==0)
        detail=[NSString stringWithFormat:@"%@\n%@ · %@",detail,SGL(@"Recommendations"),SGL(@"Unknown")];
    BOOL drag=[self canDragSleep];
    if(sleep)detail=[NSString stringWithFormat:@"%@\n%@",detail,drag?SGL(@"Drag the line to choose when to stop"):SGL(@"Only the current track can be selected.")];
    if(_futureCancelled)detail=[NSString stringWithFormat:@"%@\n%@",detail,SGL(@"Future stop canceled: queue or playback changed.")];
    NSString *caption=nil;
    if(currentSleep){
        if(_quickTimerUID.length&&(![_quickTimerUID isEqualToString:uid]||![_quickTimerURI isEqualToString:uri])){
            _quickTimerUID=nil;_quickTimerURI=nil;
        }
        // A specific title is only claimed for an exact occurrence which
        // this queue view actually armed, not another same-URI occurrence.
        BOOL exact=uid.length&&[_quickTimerUID isEqualToString:uid]&&uri.length&&[_quickTimerURI isEqualToString:uri];
        caption=exact&&state.track.trackTitle.length?[NSString stringWithFormat:SGL(@"Pause after %@"),state.track.trackTitle]:SGL(@"End-of-track timer");
        if(exact&&project)caption=[NSString stringWithFormat:@"%@ · %@",caption,queueClock([now dateByAddingTimeInterval:left])];
    }else{_quickTimerUID=nil;_quickTimerURI=nil;}
    BOOL changeSleep=_sleepQueueActive!=sleep;
    BOOL changeClocks=![_projectedClocks isEqualToDictionary:clocks];
    BOOL changeSummary=![_summaryTitle isEqualToString:title]||![_summaryDetail isEqualToString:detail];
    BOOL changeCaption=!((_quick.sleepCaption==caption)||[_quick.sleepCaption isEqualToString:caption]);
    _sleepQueueActive=sleep;_projectedClocks=clocks;_summaryTitle=title;_summaryDetail=detail;
    _quick.sleepCaption=caption;_quick.sleepCanDrag=drag&&currentSleep;[self positionFutureBoundary];
    if(changeCaption)[self setNeedsLayout];
    if(changeSleep||(sleep&&changeClocks))[self again:nil];
    if(changeSummary)[self refreshQueueSummary];
}
- (void)refreshQuick {
    if(!_quick)return;
    SGRQueueQuickState shown=[self quickState];
    if(_futurePlan){shown.active[SGRQueueQuickNight]=YES;shown.enabled[SGRQueueQuickNight]=YES;}
    _quick.futureSleep=_futurePlan!=nil;_quick.state=shown;
    SPTPlayerTrack *track=SGPlayerState().track;NSString *identity=track.UID.length?track.UID:SGURIString(track.URI);
    NSURL *cover=[self coverOf:track];
    if(!((_quickTrack==identity)||[_quickTrack isEqualToString:identity])||!((_quickCover==cover)||[_quickCover isEqual:cover])){
        _quickTrack=[identity copy];_quickCover=cover;_quickCoverColour=nil;
        [_quick setTrackTitle:track.trackTitle artist:track.artistName image:SGNoSongCover()];
        if(cover){
            __weak typeof(self) weak=self;
            SGSongCover(cover,^(UIImage *art){
                SGRQueueView *view=weak;
                if(view&&[view->_quickTrack isEqualToString:identity]&&[view->_quickCover isEqual:cover]){
                    [view->_quick setTrackImage:art];
                    view->_quickCoverColour=art?(SGRQueueArtworkAccent(art)?:SGRPlayerImageInk(art)):nil;
                    [view refreshQuickAccent];
                }
            });
        }
    }
    [self refreshQuickAccent];
    [self refreshQueueForecast];
}
- (void)chooseQuick:(SGRQueueQuickControl)control {
    if(_futurePlan&&control==SGRQueueQuickNight){[self cancelFuture:NO];return;}
    if(_futurePlan&&(control==SGRQueueQuickShuffle||control==SGRQueueQuickRepeat))[self cancelFuture:YES];
    SGRQueueQuickState current=[self quickState];
    if(control<0||control>=SGRQueueQuickCount)return;
    if(!current.enabled[control]){[self syncAutoplayControls];return;}
    id<SPTPlayer> player=SGPlayer();SPTPlayerOptions *options=SGPlayerState().options;
    switch(control){
        case SGRQueueQuickShuffle:[player setShufflingContext:!options.shufflingContext];break;
        case SGRQueueQuickRepeat:{
            NSInteger next=(current.repeat+1)%3;BOOL context=next!=0,track=next==2;
            if(options.repeatingContext!=context)[player setRepeatingContext:context];
            if(options.repeatingTrack!=track)[player setRepeatingTrack:track];
            break;
        }
        case SGRQueueQuickInfinity:[self setAutoplay:!current.active[SGRQueueQuickInfinity]];break;
        case SGRQueueQuickNight:{
            if(!current.active[SGRQueueQuickNight]){
                _futureCancelled=NO;
                _quickTimerUID=[SGPlayerState().track.UID copy];_quickTimerURI=[SGURIString(SGPlayerState().track.URI) copy];
            }
            SGSetSleepTimer(current.active[SGRQueueQuickNight]?SGSleepTimerOff:SGSleepTimerEndOfTrack,0);break;
        }
        case SGRQueueQuickAutoMix:case SGRQueueQuickCount:break;
    }
    [self refreshQuick];
}
- (void)playerStateDidReport:(SPTPlayerState *)state {
    if(!self.window)return;
    [self validateSelection];
    [self observeFuture:state];
    NSTimeInterval now=CACurrentMediaTime();
    if(now-_forecastChecked<1)return;
    _forecastChecked=now;
    [self refreshQueueForecast];
}
- (void)playerStateDidChange:(SPTPlayerState *)state {
    if (!self.window) return;
    [self syncAutoplayControls];
    [self nameContext];
}

#pragma mark Autoplay

// Spotify's own page, another device or the switch changed it, or the account's other values did.
- (void)productState:(id)state stateDidChange:(id)change {
    [self syncAutoplayControls];
}

// It is a setting for music.
- (SGAutoplay)autoplayHere {
    NSString *uri=SGURIString(SGPlayerState().track.URI);
    BOOL music=[uri hasPrefix:@"spotify:track:"]||[uri hasPrefix:@"spotify:local:"];
    return music ? SGAutoplayNow() : SGAutoplayUnavailable;
}
- (BOOL)autoplayActionAllowed:(SGAutoplay)shown {
    NSString *uri=SGURIString(SGPlayerState().track.URI);
    BOOL music=[uri hasPrefix:@"spotify:track:"]||[uri hasPrefix:@"spotify:local:"];
    // These are Spotify's native account-setting keys, not transport mode
    // restrictions. Both buttons use the same genuine backend setter the
    // previous footer already used; backend refusal is never overridden.
    id product=SGProductState();
    BOOL nativeSetter=product&&[product respondsToSelector:@selector(writeStringToBackend:forKey:completion:on:)];
    return SGRQueueAutoplayAllowed(nativeSetter,music,shown!=SGAutoplayUnavailable);
}
- (void)syncAutoplayControls {
    [self refreshQuick];
    [self followAutoplay];
    SGAutoplay actual=[self autoplayHere];
    _switch.enabled=[self autoplayActionAllowed:actual];
    [_switch setOn:actual==SGAutoplayOn animated:YES];
}

- (void)followAutoplay {
    // Before Spotify's queue has been read there is nothing to show.
    if (self.window && _tracks && [self autoplayHere] != _autoplay) [self show];
}

- (void)showAutoplayAfter:(SGAutoplay)shown {
    if (_autoplay == shown) return;
    SGLog(@"redesign queue: autoplay is %@", _autoplay == SGAutoplayOn ? @"on" : _autoplay == SGAutoplayOff ? @"off" : @"not the listener's to change here");
    // The one switch moves; a header made anew would cut that short, and lose VoiceOver's place.
    if (_autoplay == SGAutoplayUnavailable || shown == SGAutoplayUnavailable) [self fillHeaderOf:SGQueuePartAutoplay];
    else [_switch setOn:_autoplay == SGAutoplayOn animated:YES];
}

- (void)setAutoplay:(BOOL)on {
    // Both controls use this same native account-setting path. Re-read its
    // own eligibility at the point of action; stale UI never authorizes it.
    SGAutoplay actual=[self autoplayHere];
    if(![self autoplayActionAllowed:actual]||(actual==SGAutoplayOn)==on){
        [self syncAutoplayControls];return;
    }
    [self cancelFuture:YES];
    __weak SGRQueueView *weakSelf = self;
    SGSetAutoplay(on, ^(SGAutoplayChange change) {
        SGRQueueView *view = weakSelf;
        if(view){
            if(change==SGAutoplaySaved)view->_autoplaySaveFailed=NO;
            else if(change==SGAutoplayNotSaved)view->_autoplaySaveFailed=YES;
            [view syncAutoplayControls];
        }
        if (change == SGAutoplaySaved) return;
        BOOL refused = change == SGAutoplayRefused;
        [SGAlbumQueueNotice showIn:nil title:refused ? SGL(@"Could not change Autoplay") : SGL(@"Autoplay was not saved")
                            detail:refused ? nil : SGL(@"It can change back later.") symbol:@"exclamationmark.circle"];
    });
    [self syncAutoplayControls];
}

#pragma mark what is shown

- (void)changed {
    if (self.window) [self show];
    else if (!_editor.busy) [self unobserve];
}

- (void)show {
    [self validateSelection];
    if(_futurePlan)[self observeFuture:SGPlayerState()];
    [self refreshQuick];
    NSMutableDictionary<NSString *, SPTPlayerTrack *> *tracks = [NSMutableDictionary dictionary];
    NSDiffableDataSourceSnapshot<NSNumber *, NSString *> *snapshot = [NSDiffableDataSourceSnapshot new];
    NSMutableArray<NSString *> *played = [NSMutableArray array];
    for (SPTPlayerTrack *track in _played) {
        if ([SGURIString(track.URI) hasPrefix:@"spotify:ad:"]) continue;
        // Counted from the first, so a song that ends adds a row and renames none.
        NSString *identifier = [NSString stringWithFormat:@"<%lu %@", (unsigned long)played.count, track.UID.length ? track.UID : SGURIString(track.URI)];
        tracks[identifier] = track;
        [played addObject:identifier];
    }
    if (played.count) {
        [snapshot appendSectionsWithIdentifiers:@[@(kPlayed)]];
        [snapshot appendItemsWithIdentifiers:played];
    }
    // A real, empty layout section represents the now-playing cover and action
    // row. It is not a fake queue item and can never be selected or reordered.
    [snapshot appendSectionsWithIdentifiers:@[@(kHeading)]];
    SGAutoplay shown = _autoplay;
    _autoplay = [self autoplayHere];
    BOOL comes = NO,finite=NO;
    for (NSInteger part = SGQueuePartQueued; part < SGQueuePartHidden; part++) {
        NSMutableArray<NSString *> *keys = [NSMutableArray array];
        for (SGQueueEntry *entry in _editor.entries) {
            if (entry.part != part) continue;
            tracks[entry.key] = entry.track;
            [keys addObject:entry.key];
        }
        if (keys.count){comes=YES;if(part<SGQueuePartAutoplay)finite=YES;}
        // An explicitly known empty finite queue may still show its summary.
        else if(part==SGQueuePartComing&&!finite&&_forecastTrackUID.length&&[_forecastTrackUID isEqualToString:SGPlayerState().track.UID]&&!_editor.busy){comes=YES;finite=YES;}
        // The native account switch remains available even before any
        // actual recommendation entries have been reported by the provider.
        else if (part != SGQueuePartAutoplay || !SGRQueueAutoplaySectionVisible(_autoplay!=SGAutoplayUnavailable,NO)) continue;
        [snapshot appendSectionsWithIdentifiers:@[@(part)]];
        [snapshot appendItemsWithIdentifiers:keys];
    }
    NSDictionary<NSString *, SPTPlayerTrack *> *old = _tracks;
    _tracks = tracks;
    _empty.hidden = comes;
    NSDiffableDataSourceSnapshot<NSNumber *, NSString *> *before = _source.snapshot;
    BOOL same = [before.sectionIdentifiers isEqualToArray:snapshot.sectionIdentifiers];
    for (NSNumber *section in same ? snapshot.sectionIdentifiers : @[])
        same = same && [[before itemIdentifiersInSectionWithIdentifier:section] isEqualToArray:[snapshot itemIdentifiersInSectionWithIdentifier:section]];
    if (same) {
        [self nameContext];
        [self showAutoplayAfter:shown];
        return;
    }
    _placing = YES;
    // A row under the finger would be dropped into a list that is no longer there.
    [_list cancelInteractiveMovement];
    // Another song plays: the rows on screen stay where they are, so only an edit is animated.
    BOOL edit = before.numberOfItems && [before indexOfSectionIdentifier:@(kPlayed)] == [snapshot indexOfSectionIdentifier:@(kPlayed)]
             && (!played.count || [[before itemIdentifiersInSectionWithIdentifier:@(kPlayed)] isEqualToArray:played]);
    CGFloat from = _next, y = 0;
    NSString *kept = _scrolled && !edit ? [self rowKeptIn:snapshot of:old at:&y] : nil;
    BOOL sectionsChanged=![before.sectionIdentifiers isEqualToArray:snapshot.sectionIdentifiers];
    __weak SGRQueueView *weak=self;
    [_source applySnapshot:snapshot animatingDifferences:edit && self.window && !SGRReduceMotion() completion:^{
        if(sectionsChanged){ SGRQueueView *view=weak; if(view)[view->_list.collectionViewLayout invalidateLayout]; }
    }];
    [self settle];
    _placing = YES;
    if (kept) _list.contentOffset = CGPointMake(0, MAX(0, CGRectGetMinY([_list layoutAttributesForItemAtIndexPath:[_source indexPathForItemIdentifier:kept]].frame) - y));
    else if (_scrolled && !edit && before.numberOfItems) _list.contentOffset = CGPointMake(0, MAX(0, _list.contentOffset.y + _next - from));
    _placing = NO;
    [self updateScrollHeading];
    [self scheduleVisibleEntrance];
    [self nameContext];
    [self showAutoplayAfter:shown];
}

// The first row on screen that `snapshot` has too, and how far under the list's top it is. A played song is known by its UID:
// where Spotify drops the oldest one, the others are counted anew.
- (NSString *)rowKeptIn:(NSDiffableDataSourceSnapshot<NSNumber *, NSString *> *)snapshot of:(NSDictionary<NSString *, SPTPlayerTrack *> *)old at:(CGFloat *)y {
    for (NSIndexPath *path in [_list.indexPathsForVisibleItems sortedArrayUsingSelector:@selector(compare:)]) {
        UICollectionViewLayoutAttributes *attr=[_list layoutAttributesForItemAtIndexPath:path];
        if(attr&&CGRectGetMaxY([_list convertRect:attr.frame toView:self])<=_visibleTop+.5)continue;
        NSString *row = [_source itemIdentifierForIndexPath:path], *kept = nil;
        if (![row hasPrefix:@"<"]) kept = [snapshot indexOfItemIdentifier:row ?: @""] == NSNotFound ? nil : row;
        else if (old[row].UID.length && [snapshot indexOfSectionIdentifier:@(kPlayed)] != NSNotFound)
            for (NSString *played in [snapshot itemIdentifiersInSectionWithIdentifier:@(kPlayed)])
                if ([_tracks[played].UID isEqualToString:old[row].UID]) kept = played;
        if (!kept) continue;
        *y = CGRectGetMinY([_list layoutAttributesForItemAtIndexPath:path].frame) - _list.contentOffset.y;
        return kept;
    }
    return nil;
}

// What comes is at the top until the listener scrolls, with what played above it, out of sight.
- (void)settle {
    _placing = YES;
    [_list layoutIfNeeded];
    // Rows that come on screen are measured only then, which moves what is under them.
    for (int pass = 0; pass < 3; pass++) {
        NSArray<NSNumber *> *sections = _source.snapshot.sectionIdentifiers;
        NSInteger first = [sections indexOfObject:@(kHeading)];
        if(first==NSNotFound)first=0;
        CGFloat all = _list.contentSize.height;
        _next = first == 0 ? 0 : all;
        if (first && first < (NSInteger)sections.count)
            _next = CGRectGetMinY([_list layoutAttributesForSupplementaryElementOfKind:UICollectionElementKindSectionHeader atIndexPath:[NSIndexPath indexPathForItem:0 inSection:first]].frame);
        CGFloat foot = MAX(kFade+22, _list.bounds.size.height - (all - _next));
        // The native sticky section header must stop directly BELOW the
        // fixed five controls, rather than at the bare collection-view edge.
        if (fabs(_list.contentInset.bottom - foot) > 0.5||fabs(_list.contentInset.top-_controlHeight)>.5)
            _list.contentInset = UIEdgeInsetsMake(_controlHeight, 0, foot, 0);
        if (!_scrolled && fabs(_list.contentOffset.y - _next) > 0.5) _list.contentOffset = CGPointMake(0, _next);
        [_list layoutIfNeeded];
        _height = _list.contentSize.height;
        if (fabs(_height - all) < 0.5) break;
    }
    _placing = NO;
    [self updateScrollHeading];
}

- (CGFloat)headingOffset{return _headingOffset;}
- (void)setTrackHeadingHeight:(CGFloat)height{
    height=isfinite(height)?fmax(0,height):0;
    if(fabs(_trackHeadingHeight-height)<.5)return;
    _trackHeadingHeight=height;[self setNeedsLayout];
}
- (void)updateScrollHeading {
    CGFloat back=fmax(0,_next-_list.contentOffset.y);
    CGFloat slide=back>0?-back:SGRQueueHeadingOffset(_list.contentOffset.y,_next,_spacerHeight);
    CGFloat top=back>0?-fmin(back,self.bounds.size.height):SGRQueueHeadingOffset(slide,0,_trackHeadingHeight);
    _headingOffset=top;
    [CATransaction begin];[CATransaction setDisableActions:YES];
    CGFloat controlsY=SGRQueuePinnedControlsOrigin(_list.contentOffset.y,_next,_trackHeadingHeight);
    _quick.frame=CGRectMake(0,controlsY,self.bounds.size.width,_controlHeight);
    _quick.hidden=_controlHeight<=0||CGRectGetMaxY(_quick.frame)<=.5||CGRectGetMinY(_quick.frame)>=self.bounds.size.height;
    _quick.accessibilityElementsHidden=_quick.hidden;
    _visibleTop=back>0?0:CGRectGetMaxY(_quick.frame);
    for(NSIndexPath *path in [_list indexPathsForVisibleSupplementaryElementsOfKind:UICollectionElementKindSectionHeader]){
        if([self partAt:path.section]!=SGQueuePartComing)continue;
        UICollectionViewListCell *header=(id)[_list supplementaryViewForElementKind:UICollectionElementKindSectionHeader atIndexPath:path];
        if(!header)continue;
        CGRect frame=[header convertRect:header.bounds toView:self];
        BOOL pinned=CGRectGetMinY(frame)<=_controlHeight+1&&CGRectGetMaxY(frame)>_controlHeight;
        // The native header is pushed off by the following section; its
        // exposed portion still occludes rows while the controls stay pinned.
        if(pinned)_visibleTop=fmax(_visibleTop,CGRectGetMaxY(frame));
    }
    // Keep the genuine player field visible through the sticky title while
    // clipping only the song rows underneath it. No flat-color overlay over
    // the artwork gradient, and no clipped row can steal a tap or VoiceOver.
    for(SGRQueueCell *cell in _list.visibleCells){
        CGRect frame=[cell convertRect:cell.bounds toView:self];
        cell.queueOcclusion=fmax(0,_visibleTop-CGRectGetMinY(frame));
    }
    // A nonsticky Queued/Autoplay heading or the real footer may pass behind
    // the pinned controls as well. Clip its content rather than leaving text
    // or an accessory visible between the translucent capsules.
    for(NSString *kind in @[UICollectionElementKindSectionHeader,UICollectionElementKindSectionFooter]){
        for(NSIndexPath *path in [_list indexPathsForVisibleSupplementaryElementsOfKind:kind]){
            NSInteger part=[self partAt:path.section];
            if(part==kHeading)continue;
            UICollectionReusableView *view=[_list supplementaryViewForElementKind:kind atIndexPath:path];
            if(!view)continue;
            BOOL continuation=[kind isEqualToString:UICollectionElementKindSectionHeader]&&part==SGQueuePartComing;
            CGFloat boundary=continuation?(back>0?0:CGRectGetMaxY(_quick.frame)):_visibleTop;
            CGRect frame=[view convertRect:view.bounds toView:self];
            CGFloat cut=fmax(0,fmin(view.bounds.size.height,boundary-CGRectGetMinY(frame)));
            CALayer *mask=[view.layer.mask.name isEqualToString:@"vitrine.queue.supplementary.occlusion"]?view.layer.mask:nil;
            if(cut<.25){
                if(mask){view.layer.mask=nil;view.accessibilityElementsHidden=NO;}
            }else if(!view.layer.mask||mask){
                if(!mask){mask=[CALayer layer];mask.name=@"vitrine.queue.supplementary.occlusion";mask.backgroundColor=UIColor.blackColor.CGColor;view.layer.mask=mask;}
                mask.frame=CGRectMake(0,cut,view.bounds.size.width,fmax(0,view.bounds.size.height-cut));
                view.accessibilityElementsHidden=cut>=view.bounds.size.height-.5;
            }
        }
    }
    [CATransaction commit];
    if(self.headingScrolled)self.headingScrolled(top);
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    CGFloat height = bounds.size.height;
    if (height < 1) return;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    CGFloat oldSpacer=_spacerHeight, oldOffset=_list.contentOffset.y,oldNext=_next;
    _controlHeight=[_quick heightForRoom:MAX(0,height-_trackHeadingHeight)];
    _spacerHeight=_trackHeadingHeight+_controlHeight;
    BOOL changed=fabs(oldSpacer-_spacerHeight)>.5;
    CGRect listBounds=CGRectMake(0,0,bounds.size.width,height);
    _listViewport.frame=listBounds;
    _fade.frame = listBounds;
    CGFloat listHeight=listBounds.size.height;
    _fade.locations = @[@0, @(MIN(.45,kFade / 2 / listHeight)), @(MAX(.55,1 - kFade / listHeight)), @1];
    [CATransaction commit];
    _placing = YES;
    if (!CGRectEqualToRect(_list.frame, listBounds)) _list.frame = listBounds;
    if(changed)[_list.collectionViewLayout invalidateLayout];
    _empty.font = SGRFont(UIFontTextStyleBody, UIFontWeightRegular, UIContentSizeCategoryAccessibilityExtraLarge);
    _empty.frame = CGRectInset(CGRectMake(0,_spacerHeight,bounds.size.width,fmax(1,height-_spacerHeight)),_margin,0);
    [self settle];
    // Changing the timer or rotating adjusts the spacer, not the row under
    // the finger. An already scrolled position follows the measured change.
    if(changed&&_scrolled&&oldSpacer>0&&oldOffset-oldNext>=oldSpacer){
        _placing=YES;
        _list.contentOffset=CGPointMake(0,fmax(0,oldOffset+_next-oldNext+_spacerHeight-oldSpacer));
        _placing=NO;
    }
    [self updateScrollHeading];[self positionFutureBoundary];
}

- (void)setMargin:(CGFloat)margin {
    if (_margin == margin) return;
    _margin = margin;
    _quick.margin=margin;
    [_list reloadData];
}

// Listens to Spotify only while on screen, or until the edits made there are in its queue.
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (!self.window) {
        [self endSelection];[self cancelFuture:YES];[self cancelEntrance];
        if (_editor.busy) _held = self;
        else [self unobserve];
        return;
    }
    _held = nil;
    _introPending=!SGRReduceMotion();_introReady=NO;_introScheduled=NO;_introGeneration++;
    [self refreshQuick];
    if (!_observed) {
        id<SGRQueuePlayer> player = SGPlayer();
        _observed = player;
        [player addPlayerQueueObserver:self];
        SGAddPlayerStateObserver(self);
        SGAddAutoplayObserver(self);
    }
    [_editor reload];
    // The parent supplies its real stage fade delay. Rows are prepared but
    // must not finish animating in the hidden stage before the artwork shrinks.
    if(_introPending)for(NSIndexPath *path in _list.indexPathsForVisibleItems){
        NSString *identifier=[_source itemIdentifierForIndexPath:path];
        if(identifier.length&&![identifier hasPrefix:@"<"])SGRQueuePrepareEntry([_list cellForItemAtIndexPath:path]);
    }
}

- (void)cancelEntrance {
    if(!_introPending)return;
    _introGeneration++;_introPending=NO;_introReady=NO;_introScheduled=NO;
    for(UICollectionViewCell *cell in _list.visibleCells)SGRQueueResetEntry(cell);
}
- (void)scheduleVisibleEntrance {
    if(!_introPending||!_introReady||_introScheduled)return;
    _introScheduled=YES;
    NSUInteger generation=_introGeneration;__weak SGRQueueView *weak=self;
    dispatch_async(dispatch_get_main_queue(), ^{
        SGRQueueView *view=weak;
        if(!view||generation!=view->_introGeneration)return;
        view->_introScheduled=NO;
        if(!view.window||!view->_introPending||!view->_introReady)return;
        if(SGRReduceMotion()){[view cancelEntrance];return;}
        NSMutableArray<UICollectionViewCell *> *cohort=[NSMutableArray array];
        // Layout callbacks can arrive out of order. Use the actual visible
        // positions after the snapshot settles, not that callback order.
        for(NSIndexPath *path in [view->_list.indexPathsForVisibleItems sortedArrayUsingSelector:@selector(compare:)]){
            NSString *identifier=[view->_source itemIdentifierForIndexPath:path];
            UICollectionViewCell *cell=[view->_list cellForItemAtIndexPath:path];
            if(cell&&identifier.length&&![identifier hasPrefix:@"<"])[cohort addObject:cell];
        }
        if(!cohort.count)return; // a late native queue response starts once, on arrival
        view->_introPending=NO;view->_introReady=NO;
        SGLog(@"queue: staggered entrance for %lu visible rows",(unsigned long)cohort.count);
        for(NSUInteger index=0;index<cohort.count;index++){
            if(index<8)SGRQueueAnimateEntry(cohort[index],index,NO);
            else SGRQueueResetEntry(cohort[index]);
        }
    });
}
- (void)beginEntranceAfterDelay:(NSTimeInterval)delay {
    if(!_introPending)return;
    if(SGRReduceMotion()){[self cancelEntrance];return;}
    NSUInteger generation=_introGeneration;__weak SGRQueueView *weak=self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(fmax(0,delay)*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
        SGRQueueView *view=weak;
        if(!view||!view.window||generation!=view->_introGeneration||!view->_introPending)return;
        view->_introReady=YES;SGLog(@"queue: stage entrance ready");[view scheduleVisibleEntrance];
    });
}

- (void)unobserve {
    [_observed removePlayerQueueObserver:self];
    _observed = nil;
    SGRemoveAutoplayObserver(self);
    // Not in the middle of the editor's own work.
    if (_held) dispatch_async(dispatch_get_main_queue(), ^{ if (!self.window) self->_held = nil; });
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
    [_observed removePlayerQueueObserver:self];
}

#pragma mark Spotify

- (void)player:(id)player queueDidChange:(SPTPlayerQueueImplementation *)queue {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!self->_observed || ![queue respondsToSelector:@selector(nextTracks)]) return;
        self->_played = queue.prevTracks ?: @[];
        NSString *uid=SGPlayerState().track.UID;
        self->_forecastTrackUID=uid.length&&[queue.track.UID isEqualToString:uid]?[uid copy]:nil;
        [self->_editor queueIs:queue.nextTracks ?: @[]];
    });
}

- (void)readQueue:(void (^)(id, NSArray<SPTPlayerTrack *> *))done {
    [(id<SGRQueuePlayer>)SGPlayer() getQueueWithCallback:^(SPTPlayerQueueImplementation *queue) {
        dispatch_async(dispatch_get_main_queue(), ^{
            self->_played = queue.prevTracks ?: @[];
            // One of an earlier song is shown and not written to: Spotify's next report is on its way. Nor is a Jam's or
            // the DJ's that began since.
            NSString *playing = SGPlayerState().track.UID;
            BOOL matches=playing.length&&[queue.track.UID isEqualToString:playing]&&SGRPlayerQueueFits();
            self->_forecastTrackUID=matches?[playing copy]:nil;
            done(matches?queue:nil,queue.nextTracks?:@[]);
        });
    }];
}

- (void)write:(NSArray<SPTPlayerTrack *> *)next in:(SPTPlayerQueueImplementation *)queue done:(void (^)(BOOL))done {
    SPTPlayerQueueImplementation *edited = [queue copy];
    edited.nextTracks = next;
    SGLog(@"redesign queue: from %lu to %lu songs", (unsigned long)queue.nextTracks.count, (unsigned long)next.count);
    SPTask *task = [(id<SGRQueuePlayer>)SGPlayer() setQueue:edited];
    [task addCallback:^(id value) { dispatch_async(dispatch_get_main_queue(), ^{ done(YES); }); }];
    [task addErrorCallback:^(NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            SGLog(@"redesign queue: Spotify refused the change: %@", SGErrorCode(error));
            done(NO);
        });
    }];
}

- (void)add:(SPTPlayerTrack *)track done:(void (^)(BOOL))done {
    SPTask *task = [(id<SGRQueuePlayer>)SGPlayer() addToQueue:track];
    [task addCallback:^(id value) { dispatch_async(dispatch_get_main_queue(), ^{ done(YES); }); }];
    [task addErrorCallback:^(NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            SGLog(@"redesign queue: Spotify did not add a song: %@", SGErrorCode(error));
            done(NO);
        });
    }];
}

- (void)after:(double)seconds do:(dispatch_block_t)block {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(seconds * NSEC_PER_SEC)), dispatch_get_main_queue(), block);
}

// Whether the server knows more of a song or an episode than the queue has: Spotify gives those far down it as an address alone.
static BOOL lacks(SPTPlayerTrack *track) {
    NSString *address = SGURIString(track.URI);
    return !track.trackTitle.length && ([address hasPrefix:@"spotify:track:"] || isEpisode(address));
}

// The songs and episodes without a name from `path` on, together, each asked for once while the list is open.
- (void)nameFrom:(NSIndexPath *)path {
    _asking = NO;
    NSMutableArray<NSString *> *addresses = [NSMutableArray array];
    NSArray<NSString *> *all = _source.snapshot.itemIdentifiers;
    NSUInteger from = [all indexOfObject:[_source itemIdentifierForIndexPath:path] ?: @""];
    for (NSUInteger i = from; i < all.count && addresses.count < kAskedAtOnce; i++) {
        NSString *address = SGURIString(_tracks[all[i]].URI);
        if (!lacks(_tracks[all[i]]) || [_asked containsObject:address]) continue;
        [_asked addObject:address];
        [addresses addObject:address];
    }
    NSIndexSet *episodes = [addresses indexesOfObjectsPassingTest:^BOOL(NSString *address, NSUInteger i, BOOL *stop) { return isEpisode(address); }];
    [self name:[addresses objectsAtIndexes:episodes] as:SGMetadataEpisode];
    [addresses removeObjectsAtIndexes:episodes];
    [self name:addresses as:SGMetadataTrack];
}

- (void)name:(NSArray<NSString *> *)addresses as:(uint64_t)wanted {
    if (!addresses.count) return;
    __weak SGRQueueView *weakSelf = self;
    SGSpotifyMetadata(SGMetadataRequest(addresses, @[@(wanted)]), ^(NSData *data, NSInteger status, NSError *error) {
        NSMutableDictionary<NSString *, SGRQueueSong *> *songs = [NSMutableDictionary dictionary];
        SGMetadataEach(data, ^(NSString *uri, uint64_t kind, NSArray<SGPBField *> *message) {
            if (kind == wanted) songs[uri] = kind == SGMetadataEpisode ? episodeIn(message) : songIn(message);
        });
        dispatch_async(dispatch_get_main_queue(), ^{
            SGRQueueView *view = weakSelf;
            if (!view) return;
            if (!songs.count) SGLog(@"redesign queue: %lu songs not named, status %ld", (unsigned long)addresses.count, (long)status);
            [view->_songs addEntriesFromDictionary:songs];
            [view again:nil];
        });
    });
}

#pragma mark the listener

- (void)collectionView:(UICollectionView *)list willDisplayCell:(UICollectionViewCell *)cell forItemAtIndexPath:(NSIndexPath *)path {
    NSString *identifier = [_source itemIdentifierForIndexPath:path], *address = SGURIString(_tracks[identifier ?: @""].URI);
    if(identifier.length&&![identifier hasPrefix:@"<"]&&_introPending){
        if(SGRReduceMotion())[self cancelEntrance];
        else {SGRQueuePrepareEntry(cell);[self scheduleVisibleEntrance];}
    }
    if (_asking || !lacks(_tracks[identifier ?: @""]) || [_asked containsObject:address]) return;
    _asking = YES;   // the rows that come up with this one are asked for with it
    dispatch_async(dispatch_get_main_queue(), ^{ [self nameFrom:path]; });
}

// By a finger, VoiceOver, or a row held at the edge. UIKit moves the list as well, when a row or a heading turns out
// taller than it had guessed.
- (void)scrollViewWillBeginDragging:(UIScrollView *)scroll { [self cancelEntrance]; }
- (void)scrollViewDidScroll:(UIScrollView *)scroll {
    if (_placing) return;
    [self updateScrollHeading];
    [self positionFutureBoundary];
    if (scroll.isTracking || scroll.isDecelerating || fabs(scroll.contentSize.height - _height) < 0.5) { _scrolled = YES; return; }
    _height = scroll.contentSize.height;
    [self setNeedsLayout];
}

- (UIView *)selectionActions{return _selectionActions;}
- (BOOL)selecting{return _selecting;}
- (UIColor *)selectionColor{return [_quick sleepBoundaryColor]?:SGRPlayerLitColor();}
- (BOOL)selectionViewAllowed:(NSString *)uid context:(NSString *)context {
    SPTPlayerState *state=SGPlayerState();
    return self.window&&SGRPlayerQueueFits()&&uid.length&&[state.track.UID isEqualToString:uid]&&
        context.length&&[SGURIString(state.contextURI) isEqualToString:context]&&state.options;
}
- (BOOL)selectionWriteAllowed:(NSString *)uid context:(NSString *)context {
    SPTPlayerState *state=SGPlayerState();SPTPlayerRestrictions *restrictions=state.restrictions;
    return [self selectionViewAllowed:uid context:context]&&sgQueueTrustedAtLoad&&!SGHidden(SGKeyFakePremium)&&
        [_forecastTrackUID isEqualToString:uid]&&
        !state.options.repeatingTrack&&!state.options.repeatingContext&&restrictions&&
        [restrictions respondsToSelector:@selector(disallowSetQueue)]&&!restrictions.disallowSetQueue;
}
- (BOOL)selectionKey:(NSString *)key {
    if(!key.length||[key hasPrefix:@"<"])return NO;
    for(SGQueueEntry *entry in _editor.entries)if([entry.key isEqual:key])return entry.part==SGQueuePartQueued||entry.part==SGQueuePartComing;
    return NO;
}
- (BOOL)canBeginSelection {
    SPTPlayerState *state=SGPlayerState();
    if(_editor.busy||![self selectionViewAllowed:state.track.UID context:SGURIString(state.contextURI)]||!SGQueueSelectionViewSnapshot(_editor.entries))return NO;
    for(SGQueueEntry *entry in _editor.entries)if(entry.part<SGQueuePartAutoplay)return YES;
    return NO;
}
- (BOOL)selectionHeader:(NSInteger)section {
    // The first finite heading is always the point from which to select; an
    // empty heading spacer, history and Autoplay never acquire the button.
    NSArray<NSNumber *> *parts=_source.snapshot.sectionIdentifiers;
    if(section<0||(NSUInteger)section>=parts.count)return NO;
    NSInteger part=parts[section].integerValue;
    // The Coming heading remains pinned while its rows scroll, so Done
    // stays available even if a preceding hand queue was the entry point.
    if(part==SGQueuePartComing)return YES;
    for(NSUInteger i=0;i<parts.count;i++)if(parts[i].integerValue>=SGQueuePartQueued&&parts[i].integerValue<SGQueuePartAutoplay)return i==(NSUInteger)section;
    return NO;
}
- (void)makeSelectionBar {
    NSMutableArray *buttons=[NSMutableArray array];
    __weak SGRQueueView *weak=self;
    for(NSInteger i=0;i<3;i++){
        UIButton *b=[UIButton buttonWithConfiguration:UIButtonConfiguration.filledButtonConfiguration primaryAction:[UIAction actionWithHandler:^(UIAction *action){[weak runSelection:(SGQueueSelectionAction)i];}]];
        b.accessibilityIdentifier=[NSString stringWithFormat:@"queue.selection.action.%ld",(long)i];[buttons addObject:b];
    }
    _selectionButtons=buttons;
    _selectionActions=[[UIStackView alloc]initWithArrangedSubviews:buttons];_selectionActions.axis=UILayoutConstraintAxisHorizontal;
    _selectionActions.spacing=8;_selectionActions.distribution=UIStackViewDistributionFillEqually;
    [self refreshSelectionBar];
}
- (void)refreshSelectionBar {
    NSArray *titles=@[SGL(@"Play next"),SGL(@"Move to end"),_selectedKeys.count?[NSString stringWithFormat:SGL(@"Remove %lu"),(unsigned long)_selectedKeys.count]:SGL(@"Remove")];
    NSArray *symbols=@[@"text.line.first.and.arrowtriangle.forward",@"text.line.last.and.arrowtriangle.forward",@"trash"];
    BOOL valid=_selecting&&![self->_editor busy]&&[self selectionWriteAllowed:_selectionUID context:_selectionContext]&&SGPlayerState().options.shufflingContext==_selectionShuffle&&
        [SGQueueSelectionSnapshot(_editor.entries) isEqualToArray:_selectionSnapshot];
    for(NSUInteger i=0;i<_selectionButtons.count;i++){
        NSArray *proposed=valid?SGQueueSelectionApply(_editor.entries,_selectedKeys,(SGQueueSelectionAction)i):nil;
        BOOL enabled=proposed&&![([proposed valueForKey:@"key"]) isEqualToArray:[_editor.entries valueForKey:@"key"]];
        UIButtonConfiguration *look=UIButtonConfiguration.filledButtonConfiguration;
        UIColor *ink=i==SGQueueSelectionRemove?[UIColor colorWithRed:1 green:.42 blue:.39 alpha:1]:UIColor.whiteColor;
        // Disabled provider mutations should look visibly subdued but remain
        // readable, not disappear into UIKit's default dark disabled tint.
        UIColor *visibleInk=[ink colorWithAlphaComponent:enabled?1:.55];
        look.attributedTitle=[[NSAttributedString alloc]initWithString:titles[i] attributes:@{NSForegroundColorAttributeName:visibleInk,NSFontAttributeName:[UIFont systemFontOfSize:13 weight:UIFontWeightSemibold]}];
        UIImage *icon=[UIImage systemImageNamed:symbols[i] withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:23 weight:UIFontWeightMedium]];
        if(!icon)icon=[UIImage systemImageNamed:i==SGQueueSelectionRemove?@"trash":i==SGQueueSelectionPlayNext?@"arrow.up.to.line":@"arrow.down.to.line"];
        look.image=[icon imageWithTintColor:visibleInk renderingMode:UIImageRenderingModeAlwaysOriginal];
        look.imagePlacement=NSDirectionalRectEdgeTop;look.imagePadding=4;look.contentInsets=NSDirectionalEdgeInsetsMake(5,2,5,2);
        look.cornerStyle=UIButtonConfigurationCornerStyleFixed;look.background.cornerRadius=17;
        UIColor *ground=[UIColor colorWithWhite:1 alpha:enabled?.17:.11];
        look.background.backgroundColor=ground;look.background.backgroundColorTransformer=^UIColor *(UIColor *color){return ground;};
        look.baseForegroundColor=visibleInk;
        look.titleTextAttributesTransformer=^NSDictionary<NSAttributedStringKey,id> *(NSDictionary<NSAttributedStringKey,id>*attrs){NSMutableDictionary *copy=[attrs mutableCopy];copy[NSForegroundColorAttributeName]=visibleInk;return copy;};
        _selectionButtons[i].configuration=look;_selectionButtons[i].enabled=enabled;
        _selectionButtons[i].accessibilityLabel=titles[i];_selectionButtons[i].accessibilityHint=enabled?nil:SGL(@"Unavailable");
    }
}
- (void)refreshSelectionUI {
    [self again:nil];
    for(NSIndexPath *path in [_list indexPathsForVisibleSupplementaryElementsOfKind:UICollectionElementKindSectionHeader]){
        NSInteger part=[self partAt:path.section];
        if(part!=SGQueuePartQueued&&part!=SGQueuePartComing)continue;
        UICollectionViewListCell *header=(id)[_list supplementaryViewForElementKind:UICollectionElementKindSectionHeader atIndexPath:path];
        if(header)[self fillHeader:header at:path.section];
    }
    [self refreshSelectionBar];
}
- (void)beginSelection {
    if(_selecting||!self.selectionChanged||![self canBeginSelection])return;
    [_list cancelInteractiveMovement];
    SPTPlayerState *state=SGPlayerState();
    _selectionUID=[state.track.UID copy];_selectionContext=[SGURIString(state.contextURI) copy];_selectionShuffle=state.options.shufflingContext;
    _selectionSnapshot=[SGQueueSelectionViewSnapshot(_editor.entries) copy];[_selectedKeys removeAllObjects];_selecting=YES;
    if(!self.selectionChanged(YES,_selectionActions)){[self endSelection];return;}
    [self refreshSelectionUI];
}
- (void)endSelection {
    if(!_selecting)return;
    _selecting=NO;[_selectedKeys removeAllObjects];_selectionSnapshot=nil;_selectionUID=nil;_selectionContext=nil;
    if(self.selectionChanged)self.selectionChanged(NO,_selectionActions);
    [self refreshSelectionUI];
}
- (BOOL)validSelection {
    return _selecting&&!_editor.busy&&[self selectionViewAllowed:_selectionUID context:_selectionContext]&&SGPlayerState().options.shufflingContext==_selectionShuffle&&
        [SGQueueSelectionViewSnapshot(_editor.entries) isEqualToArray:_selectionSnapshot];
}
- (void)validateSelection {if(_selecting&&![self validSelection])[self endSelection];}
- (BOOL)toggleSelection:(NSString *)key {
    if(![self validSelection]){[self endSelection];return NO;}
    if(![self selectionKey:key])return NO;
    if([_selectedKeys containsObject:key])[_selectedKeys removeObject:key];else [_selectedKeys addObject:key];
    [self refreshSelectionUI];return YES;
}
- (void)runSelection:(SGQueueSelectionAction)action {
    if(![self validSelection]){[self endSelection];return;}
    if(![self selectionWriteAllowed:_selectionUID context:_selectionContext]||
       ![SGQueueSelectionSnapshot(_editor.entries) isEqualToArray:_selectionSnapshot]||
       !SGQueueSelectionApply(_editor.entries,_selectedKeys,action))return;
    [self cancelFuture:YES];
    NSString *uid=[_selectionUID copy],*context=[_selectionContext copy];NSArray *snapshot=[_selectionSnapshot copy];NSSet *keys=[_selectedKeys copy];BOOL shuffle=_selectionShuffle;
    __weak SGRQueueView *weak=self;[self endSelection];
    [_editor editSelection:keys action:action expected:snapshot authorize:^BOOL{return [weak selectionWriteAllowed:uid context:context]&&SGPlayerState().options.shufflingContext==shuffle;}];
}
- (void)collectionView:(UICollectionView *)list didSelectItemAtIndexPath:(NSIndexPath *)path {
    [list deselectItemAtIndexPath:path animated:YES];
    NSString *identifier = [_source itemIdentifierForIndexPath:path];
    if(_selecting){[self toggleSelection:identifier];return;}
    SPTPlayerTrack *track = _tracks[identifier ?: @""];
    if (!track) return;
    [self cancelFuture:YES];
    SGPlayFeedback(SGFeedbackSkip);
    _scrolled = NO;
    id<SGRQueuePlayer> player = SGPlayer();
    if ([identifier hasPrefix:@"<"]) [player skipToPreviousTrackWithOptions:nil track:track];
    else [player skipToNextTrackWithOptions:nil track:track];
}

// A song stays in its own part (SGQueueEdit.h).
- (NSIndexPath *)collectionView:(UICollectionView *)list targetIndexPathForMoveOfItemFromOriginalIndexPath:(NSIndexPath *)from
             atCurrentIndexPath:(NSIndexPath *)current toProposedIndexPath:(NSIndexPath *)proposed {
    if (proposed.section == from.section) return proposed;
    return [NSIndexPath indexPathForItem:proposed.section < from.section ? 0 : [list numberOfItemsInSection:from.section] - 1 inSection:from.section];
}

- (void)dropped:(NSDiffableDataSourceTransaction *)transaction {
    // Of two neighbors that changed places it can name either, which comes to the same order.
    NSOrderedCollectionChange<NSString *> *moved = transaction.difference.insertions.firstObject;
    NSString *key = moved.object;
    NSDiffableDataSourceSnapshot<NSNumber *, NSString *> *after = transaction.finalSnapshot;
    if (!key) return;
    [self cancelFuture:YES];
    NSArray<NSString *> *part = [after itemIdentifiersInSectionWithIdentifier:[after sectionIdentifierForSectionContainingItemIdentifier:key]];
    NSUInteger place = [part indexOfObject:key];
    SGPlayFeedback(SGFeedbackRelease);
    // Not in the middle of UIKit's own change of the list.
    dispatch_async(dispatch_get_main_queue(), ^{
        if (![self->_editor move:key after:place ? part[place - 1] : nil]) [self show];
    });
}

// The rows of the part `key` is in, nil once it is gone.
- (NSArray<NSString *> *)partOf:(NSString *)key {
    if (!key) return nil;
    NSDiffableDataSourceSnapshot<NSNumber *, NSString *> *now = _source.snapshot;
    if ([now indexOfItemIdentifier:key] == NSNotFound) return nil;
    return [now itemIdentifiersInSectionWithIdentifier:[now sectionIdentifierForSectionContainingItemIdentifier:key]];
}

- (BOOL)step:(NSString *)key by:(NSInteger)by {
    NSArray<NSString *> *part = [self partOf:key];
    if (!part) return NO;
    NSInteger place = [part indexOfObject:key], to = place + by;
    if (to < 0 || to >= (NSInteger)part.count) return NO;
    NSInteger before = by > 0 ? to : to - 1;
    return [_editor move:key after:before < 0 ? nil : part[before]];
}

- (UISwipeActionsConfiguration *)swipeAt:(NSIndexPath *)path {
    if(_selecting)return nil;
    NSString *key = [_source itemIdentifierForIndexPath:path];
    if (!key) return nil;
    __weak SGRQueueView *weakSelf = self;
    UIContextualAction *remove = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive title:SGL(@"Remove")
                                                                       handler:^(UIContextualAction *action, UIView *view, void (^done)(BOOL)) {
        [weakSelf remove:key];
        done(YES);
    }];
    return [UISwipeActionsConfiguration configurationWithActions:@[remove]];
}

#pragma mark a row's menu

static UIAction *item(NSString *title, NSString *symbol, dispatch_block_t then) {
    return [UIAction actionWithTitle:title image:[UIImage systemImageNamed:symbol] identifier:nil handler:^(UIAction *action) { then(); }];
}

// The key by the time a choice is made of the song that has `key` now.
- (NSString *(^)(void))keyLater:(NSString *)key {
    NSArray<SGQueueEntry *> *then = _editor.entries;
    __weak SGRQueueView *weakSelf = self;
    return ^NSString *{
        SGRQueueView *view = weakSelf;
        return view ? SGQueueKeyNow(then, key, view->_editor.entries) : nil;
    };
}

// What a row offers, in the menu's groups. Each acts on the song itself, wherever it is by then: the queue can change while the
// menu is up.
// A file on the phone has no page and no link.
- (NSArray<NSArray<UIAction *> *> *)menuFor:(NSString *)identifier {
    SPTPlayerTrack *track = _tracks[identifier];
    if (!track) return @[];
    NSString *address = SGURIString(track.URI);
    SGRQueueSong *found = _songs[address ?: @""];
    BOOL played = [identifier hasPrefix:@"<"], song = [address hasPrefix:@"spotify:track:"], episode = isEpisode(address);
    __weak SGRQueueView *weakSelf = self;
    NSString *(^now)(void) = [self keyLater:identifier];
    NSMutableArray<UIAction *> *order = [NSMutableArray array], *places = [NSMutableArray array];
    if (played && (song || episode)) [order addObject:item(SGL(@"Add to Queue"), @"text.line.last.and.arrowtriangle.forward", ^{ [weakSelf add:address]; })];
    if (!played && ![[self partOf:identifier].firstObject isEqualToString:identifier])
        [order addObject:item(SGL(@"Move to Top"), @"arrow.up.to.line", ^{ [weakSelf moveToTop:now()]; })];
    NSString *album = SGURIString(track.metadata[@"album_uri"]) ?: found.albumURI, *artist = SGURIString(track.metadata[@"artist_uri"]) ?: found.artistURI;
    if (song && [album hasPrefix:@"spotify:album:"])
        [places addObject:item(SGL(@"Go to Album"), @"square.stack", ^{ SGOpenSpotifyURI([NSURL URLWithString:album]); })];
    if (song && [artist hasPrefix:@"spotify:artist:"])
        [places addObject:item(SGL(@"Go to Artist"), @"music.mic", ^{ SGOpenSpotifyURI([NSURL URLWithString:artist]); })];
    NSString *show = episode ? showOf(track) ?: found.showURI : nil;
    if (show) [places addObject:item(SGL(@"Go to Show"), @"square.stack", ^{ SGOpenSpotifyURI([NSURL URLWithString:show]); })];
    if (song || episode) [places addObject:item(SGL(@"Share"), @"square.and.arrow.up", ^{
        SGShareFile([NSURL URLWithString:[NSString stringWithFormat:@"https://open.spotify.com/%@/%@", song ? @"track" : @"episode", [address componentsSeparatedByString:@":"].lastObject]], nil);
    })];
    NSMutableArray<NSArray<UIAction *> *> *groups = [NSMutableArray array];
    if (order.count) [groups addObject:order];
    if (places.count) [groups addObject:places];
    if (!played) {
        UIAction *remove = item(SGL(@"Remove"), @"trash", ^{
            NSString *key = now();
            if (key) [weakSelf remove:key];
        });
        remove.attributes = UIMenuElementAttributesDestructive;
        [groups addObject:@[remove]];
    }
    return groups;
}

- (UIContextMenuConfiguration *)collectionView:(UICollectionView *)list contextMenuConfigurationForItemsAtIndexPaths:(NSArray<NSIndexPath *> *)paths point:(CGPoint)point {
    if(_selecting)return nil;
    NSString *identifier = paths.count == 1 ? [_source itemIdentifierForIndexPath:paths[0]] : nil;
    NSMutableArray<UIMenu *> *groups = [NSMutableArray array];
    for (NSArray<UIAction *> *group in identifier ? [self menuFor:identifier] : @[])
        [groups addObject:[UIMenu menuWithTitle:@"" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:group]];
    if (!groups.count) return nil;
    return [UIContextMenuConfiguration configurationWithIdentifier:identifier previewProvider:nil
                                                    actionProvider:^UIMenu *(NSArray<UIMenuElement *> *suggested) { return [UIMenu menuWithChildren:groups]; }];
}

// The row alone lifts: without this UIKit shrinks the whole width of the screen, and the cover leaves the others' edge.
- (UITargetedPreview *)lifted:(UIContextMenuConfiguration *)configuration {
    NSIndexPath *path = [_source indexPathForItemIdentifier:(NSString *)configuration.identifier];
    UICollectionViewCell *cell = path ? [_list cellForItemAtIndexPath:path] : nil;
    if (!cell.window) return nil;
    BOOL rightToLeft = cell.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
    CGFloat lead = _margin - 8, trail = 12;
    UIPreviewParameters *look = [UIPreviewParameters new];
    look.visiblePath = [UIBezierPath bezierPathWithRoundedRect:UIEdgeInsetsInsetRect(cell.bounds, UIEdgeInsetsMake(0, rightToLeft ? trail : lead, 0, rightToLeft ? lead : trail)) cornerRadius:12];
    look.backgroundColor = UIColor.clearColor;
    return [[UITargetedPreview alloc] initWithView:cell parameters:look];
}

- (UITargetedPreview *)collectionView:(UICollectionView *)list contextMenuConfiguration:(UIContextMenuConfiguration *)configuration highlightPreviewForItemAtIndexPath:(NSIndexPath *)path {
    return [self lifted:configuration];
}

- (UITargetedPreview *)collectionView:(UICollectionView *)list contextMenuConfiguration:(UIContextMenuConfiguration *)configuration dismissalPreviewForItemAtIndexPath:(NSIndexPath *)path {
    return [self lifted:configuration];
}

// The menu takes the finger from the row, which UIKit can leave highlighted.
- (void)collectionView:(UICollectionView *)list willEndContextMenuInteractionWithConfiguration:(UIContextMenuConfiguration *)configuration animator:(id<UIContextMenuInteractionAnimating>)animator {
    for (UICollectionViewCell *cell in list.visibleCells) cell.highlighted = NO;
}

- (void)moveToTop:(NSString *)key {
    if (key && [_editor move:key after:nil]) SGPlayFeedback(SGFeedbackRelease);
}

- (void)add:(NSString *)address {
    SPTPlayerTrack *track = [NSClassFromString(@"SPTPlayerTrack") trackWithURI:[NSURL URLWithString:address] andUID:nil];
    [_editor add:track done:^(BOOL added) {
        if (added) SGPlayFeedback(SGFeedbackAdd);
        // The queue it went to can be out of sight, under the songs that played.
        [SGAlbumQueueNotice showIn:nil title:added ? SGL(@"Added to Queue") : SGL(@"Could not add to the queue") detail:nil
                            symbol:added ? @"text.line.last.and.arrowtriangle.forward" : @"exclamationmark.circle"];
    }];
}

- (void)remove:(NSString *)key {
    [_editor remove:[NSSet setWithObject:key]];
}

- (void)clear {
    NSMutableSet<NSString *> *keys = [NSMutableSet set];
    for (SGQueueEntry *entry in _editor.entries) if (entry.part == SGQueuePartQueued) [keys addObject:entry.key];
    __weak SGRQueueView *weakSelf = self;
    // Those counted now: a song queued while the question is up stays.
    SGAskToErase(SGL(@"Clear Queue?"), SGL(@"The songs you queued are removed. The album or playlist plays on."), SGL(@"Clear Queue"), ^{
        SGRQueueView *view = weakSelf;
        if (view) [view->_editor remove:keys];
    });
}

@end
