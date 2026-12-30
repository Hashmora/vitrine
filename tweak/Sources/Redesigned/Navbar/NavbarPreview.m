#import "Core/SGCore.h"
#import "NavbarPreview.h"

@implementation SGRNavbarPreview {
    UIView *_tabBar;
    SGMiniPlayerPreview *_miniPlayer;
    UISegmentedControl *_mode;
    UIImageView *_leading, *_trailing;
    BOOL _compactTabs;
}

- (instancetype)initWithTabBar:(UIView *)tabBar {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _tabBar = tabBar;
    [self addSubview:_tabBar];
    _miniPlayer = [SGMiniPlayerPreview new];
    [self addSubview:_miniPlayer];
    _mode = [[UISegmentedControl alloc] initWithItems:@[SGL(@"Expanded"), SGL(@"Minimized")]];
    _mode.selectedSegmentIndex = 0;
    _mode.accessibilityLabel = SGL(@"Tab bar preview");
    [_mode addTarget:self action:@selector(modePicked:) forControlEvents:UIControlEventValueChanged];
    [self addSubview:_mode];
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
    return CGSizeMake(size.width, 32 + 8 + 64 + barHeight);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat column = self.bounds.size.width;
    CGFloat height = [_tabBar sizeThatFits:CGSizeMake(column, CGFLOAT_MAX)].height;
    _mode.frame = CGRectMake(0, 0, column, 32);
    CGFloat top = CGRectGetMaxY(_mode.frame) + 8;
    _tabBar.frame = CGRectMake(0, top + 64, column, height);
    CGFloat circle = MIN(_compactTabs ? 48 : 56, MAX(40, floor(column * 0.18)));
    CGFloat mid = top + (64 + height - circle) / 2;
    BOOL rtl = self.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
    CGFloat leading = self.minimized && !_leading.hidden ? circle + 6 : 0;
    CGFloat trailing = self.minimized && !_trailing.hidden ? circle + 6 : 0;
    _miniPlayer.frame = CGRectMake(rtl ? trailing : leading, self.minimized ? mid + (circle - 62) / 2 : top,
                                  MAX(0, column - leading - trailing), 62);
    _leading.frame = CGRectMake(rtl ? column - circle : 0, mid, circle, circle);
    _trailing.frame = CGRectMake(rtl ? 0 : column - circle, mid, circle, circle);
    _leading.layer.cornerRadius = _trailing.layer.cornerRadius = circle / 2;
}
@end
