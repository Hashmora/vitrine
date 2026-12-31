#import "Core/SGCore.h"
#import "NavbarPreview.h"

@implementation SGRNavbarPreview {
    UIView *_tabBar;
    SGMiniPlayerPreview *_miniPlayer;
    UISegmentedControl *_mode;
    UIImageView *_leading, *_trailing;
    UIButton *_shelf;
    UIImageView *_covers[3];
    BOOL _compactTabs;
}

- (instancetype)initWithTabBar:(UIView *)tabBar {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    self.backgroundColor=UIColor.blackColor; self.layer.cornerRadius=25;
    self.layer.cornerCurve=kCACornerCurveContinuous; self.layer.borderWidth=1;
    self.layer.borderColor=[UIColor colorWithWhite:1 alpha:.15].CGColor; self.clipsToBounds=YES;
    _shelf=[UIButton buttonWithType:UIButtonTypeCustom]; _shelf.accessibilityLabel=SGL(@"Tab bar preview");
    _shelf.accessibilityHint=SGL(@"Shows the next step"); _shelf.accessibilityIdentifier=@"navbar-preview-shelf";
    [_shelf addTarget:self action:@selector(toggleSampleMode) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:_shelf];
    for(NSUInteger i=0;i<3;i++) {
        UIImageView *cover=[[UIImageView alloc] initWithImage:SGMiniPreviewArtwork(i)];
        cover.contentMode=UIViewContentModeScaleAspectFill; cover.clipsToBounds=YES;
        cover.layer.cornerRadius=9; cover.layer.cornerCurve=kCACornerCurveContinuous;
        cover.backgroundColor=[UIColor colorWithWhite:.1 alpha:1];
        [_shelf addSubview:cover]; _covers[i]=cover;
        __weak UIImageView *weakCover=cover;
        SGMiniLoadPreviewArtwork(i,^(UIImage *artwork){ if(artwork) weakCover.image=artwork; });
    }
    _tabBar = tabBar;
    [self addSubview:_tabBar];
    _miniPlayer = [SGMiniPlayerPreview new];
    [self addSubview:_miniPlayer];
    _mode = [[UISegmentedControl alloc] initWithItems:@[SGL(@"Expanded"), SGL(@"Minimized")]];
    _mode.selectedSegmentIndex = 0;
    _mode.accessibilityLabel = SGL(@"Tab bar preview");
    [_mode addTarget:self action:@selector(modePicked:) forControlEvents:UIControlEventValueChanged];
    _mode.hidden=YES; [self addSubview:_mode];
    _leading = [UIImageView new];
    _trailing = [UIImageView new];
    for (UIImageView *icon in @[_leading, _trailing]) {
        icon.contentMode = UIViewContentModeCenter;
        icon.layer.cornerCurve = kCACornerCurveContinuous;
        icon.layer.masksToBounds = YES;
        [self addSubview:icon];
    }
    return self;
}

- (BOOL)minimized { return _mode.selectedSegmentIndex == 1; }

- (void)setMinimizeAvailable:(BOOL)available {
    [_mode setEnabled:available forSegmentAtIndex:1];
    if (!available) _mode.selectedSegmentIndex = 0;
}

- (void)selectMinimized {
    if ([_mode isEnabledForSegmentAtIndex:1]) _mode.selectedSegmentIndex = 1;
}

- (void)selectExpanded { _mode.selectedSegmentIndex = 0; }

- (void)toggleSampleMode {
    if (![_mode isEnabledForSegmentAtIndex:1]) return;
    _mode.selectedSegmentIndex=self.minimized?0:1; [self modePicked:_mode];
}
- (void)modePicked:(UISegmentedControl *)sender { if (self.modeChanged) self.modeChanged(); }

- (void)showState:(SGMiniPlayerPreviewState)state leading:(UIImage *)leading trailing:(UIImage *)trailing
           color:(UIColor *)color tabColor:(UIColor *)tabColor ink:(UIColor *)ink compactTabs:(BOOL)compactTabs {
    _compactTabs = compactTabs;
    _tabBar.hidden = self.minimized;
    [_miniPlayer showState:state color:color];
    _leading.image = leading;
    _trailing.image = trailing;
    _leading.hidden = !self.minimized || !leading;
    _trailing.hidden = !self.minimized || !trailing;
    for (UIImageView *icon in @[_leading, _trailing]) {
        CGFloat r, g, b, a;
        const CGFloat base = 0.17;
        if ([tabColor getRed:&r green:&g blue:&b alpha:&a])
            icon.backgroundColor = [UIColor colorWithRed:base * (1-a) + r*a green:base * (1-a) + g*a blue:base * (1-a) + b*a alpha:1];
        else icon.backgroundColor = [UIColor colorWithWhite:base alpha:1];
        icon.tintColor = ink ?: UIColor.whiteColor;
    }
    [self setNeedsLayout];
}

- (CGSize)sizeThatFits:(CGSize)size {
    CGFloat barHeight = [_tabBar sizeThatFits:CGSizeMake(size.width, CGFLOAT_MAX)].height;
    return CGSizeMake(size.width, MAX(1, MIN(210,size.width*.55)) + MAX(0,barHeight-56));
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat full=self.bounds.size.width, column=MAX(1,full-16), height=[_tabBar sizeThatFits:CGSizeMake(column,CGFLOAT_MAX)].height;
    CGFloat bottom=MAX(1,self.bounds.size.height-2), top=MAX(12,bottom-height-64);
    _shelf.frame=CGRectMake(0,0,full,MAX(1,top+18));
    CGFloat art=(full-32-16)/3;
    for(NSUInteger i=0;i<3;i++) _covers[i].frame=CGRectMake(16+i*(art+8),14,art,art);
    _tabBar.frame=CGRectMake(8,top+64,column,height);
    CGFloat circle=MIN(_compactTabs?48:56,MAX(40,floor(column*.18)));
    CGFloat mid=bottom-(circle+6);
    BOOL rtl=self.effectiveUserInterfaceLayoutDirection==UIUserInterfaceLayoutDirectionRightToLeft;
    CGFloat leading=self.minimized&&!_leading.hidden?circle+6:0;
    CGFloat trailing=self.minimized&&!_trailing.hidden?circle+6:0;
    _miniPlayer.frame=CGRectMake(8+(rtl?trailing:leading),self.minimized?mid+(circle-62)/2:top,MAX(0,column-leading-trailing),62);
    _leading.frame=CGRectMake(rtl?full-8-circle:8,mid,circle,circle);
    _trailing.frame=CGRectMake(rtl?8:full-8-circle,mid,circle,circle);
    _leading.layer.cornerRadius=_trailing.layer.cornerRadius=circle/2;

}
@end
