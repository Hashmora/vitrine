// Local, scrollable Home entry for DJ when Spotify's feed omits DJMDCElement.
// Stage 1b: a faithful wide blue DJ entry in the third Home position with
// Spotify-internal navigation. Live transcript data is stage 2, not fabricated here.
// Never instantiate Spotify's DJMDCView with fabricated Swift model memory.
#import "Core/SGCore.h"
#import "Shared/Navigation/Links.h"
#import <objc/runtime.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/message.h>

static NSString *const kSGDJPlaylist = @"spotify:playlist:37i9dQZF1EYkqdzj48dyYq";
static const CGFloat kSGDJRatio = 9.0 / 16.0;
static char kSGDJEntryStateKey;
static char kSGDJSectionPaddingKey;

@interface SGRHomeFeed : NSObject
+ (NSArray<NSString *> *)sectionKindsOf:(id)page;
@end

// The green, slightly organic Spotify DJ loop. No baked-in screenshot: the
// vector path stays crisp for any iPhone width and can animate in stage 2.
static UIBezierPath *SGDJRingPath(CGRect bounds) {
    CGFloat x = CGRectGetMinX(bounds), y = CGRectGetMinY(bounds);
    CGFloat w = CGRectGetWidth(bounds), h = CGRectGetHeight(bounds);
    UIBezierPath *path = [UIBezierPath bezierPath];
    [path moveToPoint:CGPointMake(x + .52*w, y + .07*h)];
    [path addCurveToPoint:CGPointMake(x + .92*w, y + .42*h)
          controlPoint1:CGPointMake(x + .80*w,y - .02*h)
          controlPoint2:CGPointMake(x + .77*w,y + .31*h)];
    [path addCurveToPoint:CGPointMake(x + .81*w, y + .86*h)
          controlPoint1:CGPointMake(x + 1.06*w,y + .57*h)
          controlPoint2:CGPointMake(x + 1.01*w,y + .82*h)];
    [path addCurveToPoint:CGPointMake(x + .35*w, y + .94*h)
          controlPoint1:CGPointMake(x + .65*w,y + 1.03*h)
          controlPoint2:CGPointMake(x + .47*w,y + .98*h)];
    [path addCurveToPoint:CGPointMake(x + .08*w, y + .47*h)
          controlPoint1:CGPointMake(x + .09*w,y + .88*h)
          controlPoint2:CGPointMake(x + .01*w,y + .69*h)];
    [path addCurveToPoint:CGPointMake(x + .52*w, y + .07*h)
          controlPoint1:CGPointMake(x + .15*w,y + .20*h)
          controlPoint2:CGPointMake(x + .30*w,y + .06*h)];
    [path closePath];
    return path;
}

@interface SGDJHomeEntryBanner : UIButton
@property (nonatomic, strong) CAGradientLayer *ringGradient;
@property (nonatomic, strong) CAShapeLayer *ringMask;
@property (nonatomic, strong) CAShapeLayer *ringShadow;
@property (nonatomic, strong) UILabel *brand;
@property (nonatomic, strong) UILabel *transcript;
@property (nonatomic, strong) UIView *arrowDisc;
@property (nonatomic, strong) UIImageView *arrow;
@end

@implementation SGDJHomeEntryBanner
- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.accessibilityIdentifier = @"SG.Home.DJEntry";
    self.accessibilityLabel = @"DJ, your personal music mix";
    self.accessibilityHint = @"Opens DJ in Spotify";
    self.accessibilityTraits = UIAccessibilityTraitButton;
    self.backgroundColor = [UIColor colorWithRed:9/255.0 green:89/255.0 blue:183/255.0 alpha:1];
    self.layer.cornerRadius = 8;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.clipsToBounds = YES;

    _ringShadow = [CAShapeLayer layer];
    _ringShadow.fillColor = UIColor.clearColor.CGColor;
    _ringShadow.strokeColor = [UIColor colorWithRed:.10 green:.62 blue:.86 alpha:.55].CGColor;
    _ringShadow.lineCap = kCALineCapRound;
    [self.layer addSublayer:_ringShadow];

    _ringGradient = [CAGradientLayer layer];
    _ringGradient.colors = @[(id)[UIColor colorWithRed:.09 green:.91 blue:.46 alpha:1].CGColor,
                             (id)[UIColor colorWithRed:.04 green:.81 blue:.68 alpha:1].CGColor,
                             (id)[UIColor colorWithRed:.09 green:.95 blue:.47 alpha:1].CGColor];
    _ringGradient.startPoint = CGPointMake(0,0);
    _ringGradient.endPoint = CGPointMake(1,1);
    _ringMask = [CAShapeLayer layer];
    _ringMask.fillColor = UIColor.clearColor.CGColor;
    _ringMask.strokeColor = UIColor.whiteColor.CGColor;
    _ringMask.lineCap = kCALineCapRound;
    _ringGradient.mask = _ringMask;
    [self.layer addSublayer:_ringGradient];

    _brand = [UILabel new];
    _brand.text = @"DJ";
    _brand.font = [UIFont systemFontOfSize:14 weight:UIFontWeightBold];
    _brand.textColor = UIColor.whiteColor;
    _brand.userInteractionEnabled = NO;
    [self addSubview:_brand];

    // A static, truthful fallback until the real TranscriptView and the DJ's
    // speech state are wired in. Do not present made-up speech as a transcript.
    _transcript = [UILabel new];
    _transcript.text = @"Your personal DJ";
    _transcript.font = [UIFont systemFontOfSize:19 weight:UIFontWeightSemibold];
    _transcript.numberOfLines = 2;
    _transcript.textColor = UIColor.whiteColor;
    _transcript.userInteractionEnabled = NO;
    [self addSubview:_transcript];

    _arrowDisc = [UIView new];
    _arrowDisc.backgroundColor = UIColor.whiteColor;
    _arrowDisc.userInteractionEnabled = NO;
    [self addSubview:_arrowDisc];
    _arrow = [UIImageView new];
    UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightBold];
    _arrow.image = [[UIImage systemImageNamed:@"arrow.right" withConfiguration:config]
                     imageWithTintColor:[UIColor colorWithRed:9/255.0 green:89/255.0 blue:183/255.0 alpha:1]
                     renderingMode:UIImageRenderingModeAlwaysOriginal];
    _arrow.contentMode = UIViewContentModeScaleAspectFit;
    _arrow.userInteractionEnabled = NO;
    [_arrowDisc addSubview:_arrow];

    [self addTarget:self action:@selector(openDJ) forControlEvents:UIControlEventTouchUpInside];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = CGRectGetWidth(self.bounds), height = CGRectGetHeight(self.bounds);
    CGFloat ring = MIN(height*.58, width*.44);
    CGRect circle = CGRectMake(round((width-ring)/2), round((height-ring)*.38), ring, ring);
    CGRect pathRect = CGRectInset(circle, ring*.07, ring*.07);
    CGFloat stroke = MAX(7, ring*.085);
    _ringShadow.frame = self.bounds;
    _ringShadow.path = SGDJRingPath(CGRectOffset(pathRect, 3, -3)).CGPath;
    _ringShadow.lineWidth = stroke*1.05;
    _ringGradient.frame = self.bounds;
    _ringMask.frame = _ringGradient.bounds;
    _ringMask.path = SGDJRingPath(pathRect).CGPath;
    _ringMask.lineWidth = stroke;

    _brand.frame = CGRectMake(16, height-57, 100, 18);
    _transcript.frame = CGRectMake(16, height-39, MAX(60,width-88), 29);
    _arrowDisc.frame = CGRectMake(width-56, height-52, 40, 40);
    _arrowDisc.layer.cornerRadius = 20;
    _arrow.frame = CGRectInset(_arrowDisc.bounds, 10, 10);
}

- (void)openDJ {
    NSURL *route = [NSURL URLWithString:kSGDJPlaylist];
    NSString *handler = nil;
    SGLinkRoute support = SGSpotifyURIRoute(route, &handler);
    BOOL opened = SGOpenSpotifyURI(route);
    SGLog(@"home dj: local blue entry tapped; routed=%d support=%ld handler=%@",
          opened, (long)support, handler ?: @"unknown");
}
@end

@interface SGDJHomeEntryState : NSObject
@property (nonatomic, weak) UICollectionView *feed;
@property (nonatomic, strong) SGDJHomeEntryBanner *banner;
@property (nonatomic, weak) UICollectionViewLayout *layout;
@property (nonatomic, assign) NSInteger insertionSection;
@property (nonatomic, assign) NSInteger lastSectionCount;
@property (nonatomic, assign) BOOL active;
@property (nonatomic, assign) BOOL visible;
@end
@implementation SGDJHomeEntryState
@end

static BOOL SGDJHomeAllowed(void) {
    return SGRedesignedUI() ? !SGHidden(@"spotifyglass.redesign.home.hide.dj")
                            : !SGHidden(@"spotifyglass.hide.homeDJ");
}

// Only the outer Home feed, not its nested shortcuts and shelf collections.
// Its items are Element_List.CollectionViewCell instances with HomeStructure content.
static UICollectionView *SGDJHomeFeed(UIView *root) {
    __block UICollectionView *candidate = nil;
    SGForEachView(root, ^(UIView *view) {
        if (candidate || ![view isKindOfClass:UICollectionView.class]) return;
        UICollectionView *list = (UICollectionView *)view;
        if (list.bounds.size.height < 200 || list.bounds.size.width < 250) return;
        for (UICollectionViewCell *cell in list.visibleCells) {
            if ([NSStringFromClass(cell.class) containsString:@"Element_List.CollectionViewCell"] ||
                [NSStringFromClass(cell.class) containsString:@"Element_List18CollectionViewCell"] ||
                SGClassNamed(cell.class, @"Element_List")) {
                candidate = list;
                break;
            }
        }
    });
    return candidate;
}

// Called inside the existing Home compositional section provider. By adding
// an inset to the *next* section rather than to the scroll view's top, the
// card stays between real Home sections and scrolls with them.
CGFloat SGDJHomeSectionPadding(UICollectionViewLayout *layout, NSInteger section) {
    NSNumber *index = objc_getAssociatedObject(layout, &kSGDJSectionPaddingKey);
    if (!index || index.integerValue != section) return 0;
    CGFloat width = MAX(0, layout.collectionView.bounds.size.width - 32);
    return round(width * kSGDJRatio) + 28;
}

static NSInteger SGDJHomeInsertionSection(UIViewController *page, UICollectionView *feed) {
    NSArray<NSString *> *kinds = [SGRHomeFeed sectionKindsOf:page];
    if (kinds.count < 3) return NSNotFound;
    NSInteger shelf = NSNotFound, recents = NSNotFound;
    for (NSInteger i=0; i<(NSInteger)kinds.count; i++) {
        if ([kinds[i] isEqualToString:@"shelf"] && shelf == NSNotFound) shelf = i;
        if ([kinds[i] isEqualToString:@"recents"] && recents == NSNotFound) recents = i;
    }
    // Insert after the first shelf and Recents pills, wherever the two occur.
    // Section indices are from the very same Home snapshot as the page's list.
    if (shelf == NSNotFound || recents == NSNotFound) return NSNotFound;
    NSInteger target = MAX(shelf, recents) + 1;
    if (target >= (NSInteger)feed.numberOfSections) return NSNotFound;
    return target;
}

static void SGDJHomeRemove(UIViewController *page) {
    SGDJHomeEntryState *entry = objc_getAssociatedObject(page, &kSGDJEntryStateKey);
    if (!entry.active) return;
    UICollectionViewLayout *layout = entry.layout;
    if (layout) {
        objc_setAssociatedObject(layout, &kSGDJSectionPaddingKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [layout invalidateLayout];
    }
    [entry.banner removeFromSuperview];
    entry.active = NO;
    entry.feed = nil;
    entry.layout = nil;
}

static void SGDJHomeLayout(SGDJHomeEntryState *entry) {
    if (!entry.active || !entry.feed || !entry.banner || entry.insertionSection < 0) return;
    UICollectionView *feed = entry.feed;
    CGFloat width = MAX(0, feed.bounds.size.width - 32);
    if (width < 200) return;
    NSIndexPath *nextPath = [NSIndexPath indexPathForItem:0 inSection:entry.insertionSection];
    UICollectionViewLayoutAttributes *after = [feed.collectionViewLayout layoutAttributesForItemAtIndexPath:nextPath];
    if (!after) return;
    CGFloat height = round(width*kSGDJRatio);
    CGFloat slot = SGDJHomeSectionPadding(feed.collectionViewLayout, entry.insertionSection);
    CGFloat y = CGRectGetMinY(after.frame) - slot + (slot-height)/2;
    CGRect frame = CGRectMake(16, round(y), width, height);
    if (!CGRectEqualToRect(entry.banner.frame, frame)) entry.banner.frame = frame;
}

static void SGDJHomeAttach(UIViewController *page) {
    SGDJHomeEntryState *entry = objc_getAssociatedObject(page, &kSGDJEntryStateKey);
    if (!entry.visible || !page.viewIfLoaded.window) return;
    if (!SGDJHomeAllowed()) {
        if (entry.active) SGDJHomeRemove(page);
        return;
    }
    if (entry.active && entry.feed.collectionViewLayout != entry.layout) SGDJHomeRemove(page);
    if (SGHasClass(page.view, @"DJMDCView")) {
        if (entry.active) SGDJHomeRemove(page);
        return;
    }
    if (entry.active) {
        // If Spotify replaced its feed snapshot, recalculate the third slot.
        if (entry.feed.numberOfSections != entry.lastSectionCount) {
            NSInteger target = SGDJHomeInsertionSection(page, entry.feed);
            if (target != NSNotFound && target != entry.insertionSection) {
                entry.insertionSection = target;
                objc_setAssociatedObject(entry.layout, &kSGDJSectionPaddingKey, @(target), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                [entry.layout invalidateLayout];
            }
            entry.lastSectionCount = entry.feed.numberOfSections;
        }
        SGDJHomeLayout(entry);
        return;
    }
    UICollectionView *feed = SGDJHomeFeed(page.view);
    if (!feed || ![feed.collectionViewLayout isKindOfClass:UICollectionViewCompositionalLayout.class]) return;
    NSInteger target = SGDJHomeInsertionSection(page, feed);
    if (target == NSNotFound) return;
    entry.feed = feed;
    entry.layout = feed.collectionViewLayout;
    entry.insertionSection = target;
    entry.lastSectionCount = feed.numberOfSections;
    entry.banner = [[SGDJHomeEntryBanner alloc] initWithFrame:CGRectZero];
    entry.active = YES;
    objc_setAssociatedObject(entry.layout, &kSGDJSectionPaddingKey, @(target), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [feed addSubview:entry.banner];
    [feed bringSubviewToFront:entry.banner];
    [entry.layout invalidateLayout];
    SGDJHomeLayout(entry);
    SGLog(@"home dj: wide entry placed after shelf + recents, before section %ld of %ld",
          (long)target, (long)feed.numberOfSections);
}

// Native Home has no Redesigned/HomeSections.x section-provider hook. Apply
// the same safe gap there, without changing the Home snapshot or DJ routing.
// Redesigned Home uses its existing wrapped provider instead (no double inset).
static UICollectionViewCompositionalLayoutSectionProvider SGDJNativeSectionProvider(
    UICollectionViewCompositionalLayoutSectionProvider provider,
    UICollectionViewCompositionalLayout *(^owner)(void)) {
    return ^NSCollectionLayoutSection *(NSInteger section, id<NSCollectionLayoutEnvironment> env) {
        NSCollectionLayoutSection *made = provider(section, env);
        CGFloat pad = SGDJHomeSectionPadding(owner(), section);
        if (pad > 0 && made) {
            NSDirectionalEdgeInsets insets = made.contentInsets;
            insets.top += pad;
            made.contentInsets = insets;
        }
        return made;
    };
}

%group SGDJHomeNativeLayoutHooks
%hook UICollectionViewCompositionalLayout
- (instancetype)initWithSectionProvider:(UICollectionViewCompositionalLayoutSectionProvider)provider
                          configuration:(UICollectionViewCompositionalLayoutConfiguration *)configuration {
    if (!provider) return %orig;
    __block __weak UICollectionViewCompositionalLayout *created = nil;
    UICollectionViewCompositionalLayout *layout = %orig(SGDJNativeSectionProvider(provider, ^{ return created; }), configuration);
    created = layout;
    return layout;
}
- (instancetype)initWithSectionProvider:(UICollectionViewCompositionalLayoutSectionProvider)provider {
    if (!provider) return %orig;
    __block __weak UICollectionViewCompositionalLayout *created = nil;
    UICollectionViewCompositionalLayout *layout = %orig(SGDJNativeSectionProvider(provider, ^{ return created; }));
    created = layout;
    return layout;
}
%end
%end

%group SGDJHomeLocalEntryHooks
%hook SGDJHomeEntryPage
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    UIViewController *page = (UIViewController *)self;
    SGDJHomeEntryState *entry = objc_getAssociatedObject(page, &kSGDJEntryStateKey);
    if (!entry) {
        entry = [SGDJHomeEntryState new];
        objc_setAssociatedObject(page, &kSGDJEntryStateKey, entry, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    entry.visible = YES;
    SGDJHomeAttach(page);
    __weak UIViewController *weakPage = page;
    for (NSNumber *delay in @[@0.4, @1.5, @3.0]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay.doubleValue * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            UIViewController *strong = weakPage;
            if (strong) SGDJHomeAttach(strong);
        });
    }
}
- (void)viewDidLayoutSubviews {
    %orig;
    SGDJHomeEntryState *entry = objc_getAssociatedObject(self, &kSGDJEntryStateKey);
    SGDJHomeLayout(entry);
}
- (void)viewDidDisappear:(BOOL)animated {
    %orig;
    SGDJHomeEntryState *entry = objc_getAssociatedObject(self, &kSGDJEntryStateKey);
    entry.visible = NO;
    SGDJHomeRemove((UIViewController *)self);
}
%end
%end

%ctor {
    if (!SGRedesignedUI()) %init(SGDJHomeNativeLayoutHooks);
    Class home = objc_getClass("_TtC16Home_EvoPageImpl33EvoLoadableResourceViewController");
    if (home) %init(SGDJHomeLocalEntryHooks, SGDJHomeEntryPage = home);
    else SGLog(@"home dj: local entry unavailable (Home page class missing)");
}
