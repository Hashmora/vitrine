#import "ScreenPreview.h"
#import "Shared/PreviewArtwork/SGPreviewArtwork.h"
#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"

BOOL SGPreviewShown(NSArray<SGModRow *> *rows, NSString *key, BOOL fallback) {
    for (SGModRow *row in rows) if ([row.key isEqualToString:key] && !row.flag)
        return SGFlag(key, row.defaultOn) != row.inverted;
    return fallback;
}
UIColor *SGPreviewSecondary(void) { return [UIColor colorWithWhite:1 alpha:0.65]; }
UIColor *SGPreviewSurface(void) { return [UIColor colorWithWhite:1 alpha:0.09]; }
UILabel *SGPreviewLabel(NSString *value, CGFloat size, UIFontWeight weight, UIColor *color) {
    UILabel *label = [UILabel new];
    label.text = value;
    label.textColor = color;
    label.font = [UIFont systemFontOfSize:size weight:weight];
    label.minimumScaleFactor = 0.7;
    label.adjustsFontSizeToFitWidth = YES;
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    label.isAccessibilityElement = NO;
    return label;
}
void SGPreviewHeight(UIView *view, CGFloat value) { [view.heightAnchor constraintEqualToConstant:value].active = YES; }
void SGPreviewWidth(UIView *view, CGFloat value) { [view.widthAnchor constraintEqualToConstant:value].active = YES; }
UIImageView *SGPreviewIcon(NSString *symbol, UIColor *color, CGFloat side) {
    UIImageView *view = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol]];
    view.tintColor = color; view.contentMode = UIViewContentModeScaleAspectFit;
    SGPreviewWidth(view, side); SGPreviewHeight(view, side); return view;
}
UIStackView *SGPreviewStack(NSArray<UIView *> *views, UILayoutConstraintAxis axis, CGFloat spacing) {
    UIStackView *s = [[UIStackView alloc] initWithArrangedSubviews:views];
    s.axis = axis; s.spacing = spacing; s.alignment = axis == UILayoutConstraintAxisHorizontal ? UIStackViewAlignmentCenter : UIStackViewAlignmentFill;
    return s;
}
@interface SGPreviewArtwork : UIView
@end
@implementation SGPreviewArtwork {
    CAGradientLayer *_gradient;
}
- (instancetype)initWithColor:(NSInteger)color symbol:(NSString *)symbol {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    self.layer.cornerRadius = 9; self.layer.cornerCurve = kCACornerCurveContinuous; self.clipsToBounds = YES;
    _gradient = [CAGradientLayer layer];
    _gradient.colors = @[(id)SGColorRGB(color).CGColor, (id)SGColorRGB(0x23233A).CGColor];
    _gradient.startPoint = CGPointMake(0, 0); _gradient.endPoint = CGPointMake(1, 1);
    [self.layer addSublayer:_gradient];
    UIImageView *mark = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol ?: @"music.note"]];
    mark.contentMode = UIViewContentModeScaleAspectFit; mark.tintColor = [UIColor colorWithWhite:1 alpha:0.8];
    mark.translatesAutoresizingMaskIntoConstraints = NO; [self addSubview:mark];
    [NSLayoutConstraint activateConstraints:@[
        [mark.centerXAnchor constraintEqualToAnchor:self.centerXAnchor], [mark.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        [mark.widthAnchor constraintEqualToAnchor:self.widthAnchor multiplier:0.48],
        [mark.heightAnchor constraintEqualToAnchor:self.heightAnchor multiplier:0.48]
    ]];
    return self;
}
- (void)layoutSubviews { [super layoutSubviews]; _gradient.frame = self.bounds; }
@end
UIView *SGPreviewArt(CGFloat side, NSInteger variant, NSString *symbol) {
    static const NSInteger colors[] = {0x8B6BAA, 0x327B92, 0xB67A61, 0x4D856A, 0xA66488};
    UIView *view = [[SGPreviewArtwork alloc] initWithColor:colors[(NSUInteger)variant % 5] symbol:symbol];
    SGPreviewWidth(view, side); SGPreviewHeight(view, side); return view;
}
UIView *SGPreviewRealArt(CGFloat side, NSString *url) {
    UIImageView *v=[UIImageView new]; v.contentMode=UIViewContentModeScaleAspectFill; v.clipsToBounds=YES; v.layer.cornerRadius=4;
    v.backgroundColor=SGColorRGB(0x15182D); v.image=SGPreviewCachedArtwork(url);
    __weak UIImageView *weak=v; SGPreviewLoadArtwork(url,^(UIImage *image){ weak.image=image; });
    SGPreviewHeight(v,side); SGPreviewWidth(v,side); return v;
}
static NSString *libraryTitle(NSUInteger i) { return (@[@"Starboy",@"Dua Lipa",@"BRAT",@"After Hours"])[i%4]; }
static NSString *librarySubtitle(NSUInteger i) {
    switch (i%4) {
        case 1:return SGL(@"Artist");
        case 2:return [NSString stringWithFormat:@"%@ · Charli xcx",SGL(@"Album")];
        default:return [NSString stringWithFormat:@"%@ · The Weeknd",SGL(@"Album")];
    }
}
UIView *SGPreviewLibraryCover(NSUInteger i,CGFloat side) {
    NSString *url=(@[SGPreviewStarboyArtwork,SGPreviewDuaArtwork,SGPreviewBratArtwork,SGPreviewAfterHoursArtwork])[i%4];
    UIView *art=SGPreviewRealArt(side,url); if (i%4==1) art.layer.cornerRadius=side/2; return art;
}
UIView *SGPreviewLibraryRow(NSUInteger i,BOOL compact,BOOL pinned) {
    UIView *art=SGPreviewLibraryCover(i,compact?23:34);
    UIStackView *words=SGPreviewStack(@[SGPreviewLabel(libraryTitle(i),compact?11:13,UIFontWeightSemibold,UIColor.whiteColor),
        SGPreviewLabel(librarySubtitle(i),compact?9:10,UIFontWeightRegular,SGPreviewSecondary())],UILayoutConstraintAxisVertical,1);
    UIImageView *icon=SGPreviewIcon(pinned?@"pin.fill":@"ellipsis",SGPreviewSecondary(),12);
    icon.preferredSymbolConfiguration=[UIImageSymbolConfiguration configurationWithPointSize:11 weight:UIImageSymbolWeightMedium];
    return SGPreviewStack(@[art,words,icon],UILayoutConstraintAxisHorizontal,8);
}
UIView *SGPreviewLibraryFilters(BOOL albums) {
    NSArray *names=albums?@[@"Playlists",@"Artists",@"Albums"]:@[@"Playlists",@"Artists"];
    NSMutableArray *chips=[NSMutableArray array];
    for (NSString *name in names) {
        UILabel *label=SGPreviewLabel(SGL(name),11,UIFontWeightMedium,UIColor.whiteColor); label.textAlignment=NSTextAlignmentCenter;
        label.backgroundColor=SGPreviewSurface(); label.layer.cornerRadius=12; label.clipsToBounds=YES; SGPreviewHeight(label,24); [chips addObject:label];
    }
    UIStackView *bar=SGPreviewStack(chips,UILayoutConstraintAxisHorizontal,5); bar.distribution=UIStackViewDistributionFillEqually; return bar;
}
UIView *SGPreviewLibraryGrid(BOOL small) {
    NSMutableArray *rows=[NSMutableArray array];
    NSUInteger columns=small?3:2, count=small?3:4;
    for (NSUInteger start=0;start<count;start+=columns) {
        NSMutableArray *items=[NSMutableArray array];
        for (NSUInteger i=start;i<MIN(start+columns,count);i++) {
            CGFloat side=small?42:50;
            UIView *art=SGPreviewLibraryCover(i,side);
            UILabel *label=SGPreviewLabel(libraryTitle(i),10,UIFontWeightMedium,UIColor.whiteColor); label.textAlignment=NSTextAlignmentCenter;
            UIStackView *cell=SGPreviewStack(@[art,label],UILayoutConstraintAxisVertical,2); cell.alignment=UIStackViewAlignmentCenter;
            [items addObject:cell];
        }
        UIStackView *row=SGPreviewStack(items,UILayoutConstraintAxisHorizontal,6); row.distribution=UIStackViewDistributionFillEqually;
        [rows addObject:row];
    }
    return SGPreviewStack(rows,UILayoutConstraintAxisVertical,4);
}
UIView *SGPreviewTile(NSString *title, NSString *symbol, NSString *identifier) {
    UIStackView *line = SGPreviewStack(@[SGPreviewIcon(symbol ?: @"square.stack", SGPreviewSecondary(), 16),
        SGPreviewLabel(title, 13, UIFontWeightSemibold, UIColor.whiteColor)], UILayoutConstraintAxisHorizontal, 8);
    line.layoutMarginsRelativeArrangement = YES; line.layoutMargins = UIEdgeInsetsMake(2, 8, 2, 8);
    line.backgroundColor = SGPreviewSurface(); line.layer.cornerRadius = 7; SGPreviewHeight(line, 24);
    line.accessibilityIdentifier = identifier; return line;
}

@interface SGScreenPreview : UIView
- (instancetype)initWithTitle:(NSString *)title contexts:(NSArray<NSString *> *)contexts drawing:(SGScreenPreviewDrawing)drawing compactHeight:(CGFloat)height;
- (void)showContext:(NSInteger)context row:(SGModRow *)row rows:(NSArray<SGModRow *> *)rows;
@property (nonatomic, copy) void (^selected)(NSInteger context);
@property (nonatomic, readonly) NSInteger context;
@property (nonatomic, readonly) UIView *focusedPart;
@end
@implementation SGScreenPreview {
    NSString *_title;
    UISegmentedControl *_selector;
    UIView *_card, *_content;
    UILabel *_status;
    SGScreenPreviewDrawing _drawing;
    NSString *_focusIdentifier;
    CGFloat _compactHeight;
}
- (instancetype)initWithTitle:(NSString *)title contexts:(NSArray<NSString *> *)contexts drawing:(SGScreenPreviewDrawing)drawing compactHeight:(CGFloat)height {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _compactHeight=height; _title = title; _drawing = [drawing copy]; self.accessibilityIdentifier = @"contextual-screen-preview";
    NSMutableArray *names = [NSMutableArray array];
    for (NSString *context in contexts) [names addObject:SGL(context)];
    _selector = [[UISegmentedControl alloc] initWithItems:names];
    _selector.selectedSegmentIndex = 0; _selector.accessibilityLabel = SGL(title); _selector.accessibilityIdentifier = @"contextual-screen-selector";
    [_selector addTarget:self action:@selector(selectedContext) forControlEvents:UIControlEventValueChanged];
    _selector.hidden=height>0; [self addSubview:_selector];
    _card = [UIView new]; _card.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    _card.backgroundColor = SGColorRGB(0x252529); _card.layer.cornerRadius = 22;
    _card.layer.cornerCurve = kCACornerCurveContinuous; _card.clipsToBounds = YES;
    _card.isAccessibilityElement = YES; _card.accessibilityTraits = UIAccessibilityTraitImage;
    _card.accessibilityLabel = SGL(title); _card.accessibilityIdentifier = @"contextual-screen-card";
    [self addSubview:_card];
    if (height>0) {
        _card.isAccessibilityElement=NO; self.isAccessibilityElement=YES; self.accessibilityTraits=UIAccessibilityTraitButton;
        self.accessibilityLabel=SGL(title); self.accessibilityHint=SGL(@"Shows the next step");
        [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(nextContext)]];
    }
    return self;
}
- (CGSize)sizeThatFits:(CGSize)size { return CGSizeMake(size.width, _compactHeight>0?_compactHeight:272); }
- (void)layoutSubviews {
    [super layoutSubviews];
    UIEdgeInsets m = self.layoutMargins; CGFloat w = MAX(1, self.bounds.size.width - m.left - m.right);
    _selector.frame = CGRectMake(m.left, 5, w, 32);
    _card.frame = CGRectMake(m.left, _compactHeight>0?12:45, w, MAX(1, self.bounds.size.height - (_compactHeight>0?18:51)));
}
- (NSInteger)context { return _selector.selectedSegmentIndex; }
- (void)selectedContext { if (self.selected) self.selected(self.context); }
- (void)nextContext { if (_selector.numberOfSegments) { _selector.selectedSegmentIndex=(self.context+1)%_selector.numberOfSegments; [self selectedContext]; } }
- (BOOL)accessibilityActivate { if (_compactHeight<=0) return [super accessibilityActivate]; [self nextContext]; return YES; }
- (void)showContext:(NSInteger)context row:(SGModRow *)row rows:(NSArray<SGModRow *> *)rows {
    _selector.selectedSegmentIndex = context; [_content removeFromSuperview]; [_status removeFromSuperview];
    _focusIdentifier = row.key ?: row.menuKey ?: row.title;
    _content = _drawing(context, rows);
    if (!_content) _content = [UIView new];
    _content.translatesAutoresizingMaskIntoConstraints = NO; [_card addSubview:_content];
    NSString *status = row ? SGL(row.title) : SGL(_title);
    if (row && row.key && !row.flag) status = [NSString stringWithFormat:@"%@  ·  %@", status,
        SGL(SGFlag(row.key, row.defaultOn) != row.inverted ? @"On" : @"Off")];
    else if (row.value) { NSString *value = row.value(); if (value.length) status = [NSString stringWithFormat:@"%@  ·  %@", status, value]; }
    _status = SGPreviewLabel(status, 12, UIFontWeightMedium, SGPreviewSecondary());
    _status.accessibilityIdentifier = @"contextual-screen-status"; _status.translatesAutoresizingMaskIntoConstraints = NO;
    _status.hidden=_compactHeight>0; [_card addSubview:_status];
    [NSLayoutConstraint activateConstraints:@[
        [_status.leadingAnchor constraintEqualToAnchor:_card.leadingAnchor constant:12],
        [_status.trailingAnchor constraintEqualToAnchor:_card.trailingAnchor constant:-12],
        [_status.bottomAnchor constraintEqualToAnchor:_card.bottomAnchor constant:-7],
        [_status.heightAnchor constraintEqualToConstant:22],
        [_content.leadingAnchor constraintEqualToAnchor:_card.leadingAnchor constant:12],
        [_content.trailingAnchor constraintEqualToAnchor:_card.trailingAnchor constant:-12],
        [_content.topAnchor constraintEqualToAnchor:_card.topAnchor constant:12],
        [_content.bottomAnchor constraintLessThanOrEqualToAnchor:(_compactHeight>0?_card.bottomAnchor:_status.topAnchor) constant:-5]
    ]];
    [_content setContentHuggingPriority:UILayoutPriorityDefaultHigh forAxis:UILayoutConstraintAxisVertical];
    _card.accessibilityValue = status; if (_compactHeight>0) self.accessibilityValue=status;
}
- (UIView *)focusedPart {
    if (!_focusIdentifier.length) return nil;
    return SGFirstView(_content, ^BOOL(UIView *v) { return [v.accessibilityIdentifier isEqualToString:self->_focusIdentifier]; }) ?: (_compactHeight>0?_card:_status);
}
@end

@interface SGContextSettingsPage : SGModPage
@property (nonatomic, copy) NSArray<NSString *> *contextNames;
@property (nonatomic, copy) NSArray<NSNumber *> *sectionContexts;
@property (nonatomic, copy) SGScreenPreviewDrawing drawing;
@property (nonatomic, strong) SGScreenPreview *screenPreview;
@property (nonatomic) CGFloat compactHeight;
@end
@implementation SGContextSettingsPage
- (NSArray<SGModRow *> *)previewRows {
    NSMutableArray *rows = [NSMutableArray array];
    for (SGModSection *section in self.settingsSections) [rows addObjectsFromArray:section.rows];
    return rows;
}
- (void)showContext:(NSInteger)context focus:(SGModRow *)row {
    if (context < 0 || context >= (NSInteger)self.contextNames.count) return;
    [self.screenPreview showContext:context row:row rows:[self previewRows]];
    if (row && !UIAccessibilityIsReduceMotionEnabled()) {
        __weak typeof(self) weak = self;
        [self ringInPreview:^UIView *{ return weak.screenPreview.focusedPart; }];
    }
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.screenPreview = [[SGScreenPreview alloc] initWithTitle:self.title contexts:self.contextNames drawing:self.drawing compactHeight:self.compactHeight];
    [self leadWithPreview:self.screenPreview below:@[]];
    __weak typeof(self) weak = self;
    self.screenPreview.selected = ^(NSInteger context) { [weak showContext:context focus:nil]; };
    [self showContext:0 focus:nil];
    [self.settingsSections enumerateObjectsUsingBlock:^(SGModSection *section, NSUInteger index, BOOL *stop) {
        if (index >= self.sectionContexts.count) return;
        NSInteger context = self.sectionContexts[index].integerValue;
        if (context < 0 || context >= (NSInteger)self.contextNames.count) return;
        for (SGModRow *row in section.rows) {
            if (row.flag) continue;  // no forcing remote capabilities from the preview
            __weak SGModRow *weakRow = row;
            if (row.key) {
                void (^original)(BOOL) = row.changed;
                row.changed = ^(BOOL on) { if (original) original(on); [weak showContext:context focus:weakRow]; };
            }
            if (row.chosen || row.menuKey) {
                void (^original)(NSInteger) = row.chosen;
                row.chosen = ^(NSInteger choice) { if (original) original(choice); [weak showContext:context focus:weakRow]; };
            }
            if (row.setSegmentIndex) {
                void (^original)(NSInteger) = row.setSegmentIndex;
                row.setSegmentIndex = ^(NSInteger choice) { original(choice); [weak showContext:context focus:weakRow]; };
            }
            if (row.setNumber) {
                void (^original)(double) = row.setNumber;
                row.setNumber = ^(double value) { original(value); [weak showContext:context focus:weakRow]; };
            }
        }
    }];
}
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; [self showContext:self.screenPreview.context focus:nil]; }
@end

UIViewController *SGScreenPreviewPage(NSString *title, NSString *intro, NSArray<SGModSection *> *sections,
    NSString *footer, NSArray<NSString *> *contexts, NSArray<NSNumber *> *sectionContexts, SGScreenPreviewDrawing drawing) {
    SGContextSettingsPage *page = [[SGContextSettingsPage alloc] initWithTitle:title intro:intro sections:sections footer:footer];
    page.contextNames = contexts; page.sectionContexts = sectionContexts; page.drawing = drawing; return page;
}

UIViewController *SGScreenPreviewCompactPage(NSString *title,NSString *intro,NSArray<SGModSection *> *sections,NSString *footer,NSArray<NSString *> *contexts,NSArray<NSNumber *> *sectionContexts,CGFloat height,SGScreenPreviewDrawing drawing) {
    SGContextSettingsPage *page=(SGContextSettingsPage *)SGScreenPreviewPage(title,intro,sections,footer,contexts,sectionContexts,drawing);
    page.compactHeight=height; return page;
}
