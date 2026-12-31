#import "AmbientSettings.h"
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"
#import "Shared/AudioEffects/AudioEffects.h"

NSString *SGAmbientSummary(void) {
    if (!SGDSPSwitch(SGKeyDSP) || !SGDSPSwitch(SGKeyDSPAmbient)) return @"Off";
    NSArray *names = SGDSPAmbientSoundNames();
    return names[(NSUInteger)MAX(0, MIN((NSInteger)names.count-1, (NSInteger)SGDSPNumber(SGKeyDSPAmbientSound)))];
}

// The actual sound choice is still one UIButton, but the artwork is a small
// round neutral plate with a separate caption (rather than a tinted rectangle).
@interface SGAmbientSoundButton : UIButton
- (instancetype)initWithName:(NSString *)name symbol:(NSString *)symbol;
- (void)showSelection:(BOOL)selected;
@end
@implementation SGAmbientSoundButton {
    UIView *_disc;
    UIImageView *_icon;
    UILabel *_caption;
}
- (instancetype)initWithName:(NSString *)name symbol:(NSString *)symbol {
    if (!(self=[super initWithFrame:CGRectZero])) return nil;
    _disc=[UIView new]; _disc.userInteractionEnabled=NO;
    _disc.layer.cornerCurve=kCACornerCurveContinuous;
    _icon=[[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:27 weight:UIImageSymbolWeightMedium]]];
    _icon.contentMode=UIViewContentModeScaleAspectFit; _icon.tintColor=UIColor.whiteColor; _icon.userInteractionEnabled=NO;
    [_disc addSubview:_icon]; [self addSubview:_disc];
    _caption=[UILabel new]; _caption.text=name; _caption.textAlignment=NSTextAlignmentCenter;
    _caption.font=[UIFontMetrics.defaultMetrics scaledFontForFont:[UIFont systemFontOfSize:11 weight:UIFontWeightMedium]];
    _caption.adjustsFontForContentSizeCategory=YES; _caption.adjustsFontSizeToFitWidth=YES;
    _caption.minimumScaleFactor=.75; _caption.numberOfLines=2; _caption.userInteractionEnabled=NO;
    [self addSubview:_caption];
    self.isAccessibilityElement=YES; self.accessibilityLabel=name;
    _disc.isAccessibilityElement=_icon.isAccessibilityElement=_caption.isAccessibilityElement=NO;
    [self showSelection:NO]; return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w=self.bounds.size.width,h=self.bounds.size.height;
    CGFloat diameter=MIN(70,MAX(1,w*.68));
    _disc.frame=CGRectMake((w-diameter)/2,4,diameter,diameter);
    _disc.layer.cornerRadius=diameter/2;
    CGFloat side=MIN(30,diameter*.5);
    _icon.frame=CGRectMake((diameter-side)/2,(diameter-side)/2,side,side);
    _caption.frame=CGRectMake(2,CGRectGetMaxY(_disc.frame)+7,MAX(1,w-4),MAX(1,h-CGRectGetMaxY(_disc.frame)-8));
}
- (void)showSelection:(BOOL)selected {
    _disc.backgroundColor=selected?[SGAccentMark() colorWithAlphaComponent:.15]:SGColorRGB(0x303034);
    _disc.layer.borderWidth=selected?1.5:0;
    _disc.layer.borderColor=SGAccentMark().CGColor;
    _caption.textColor=[UIColor colorWithWhite:1 alpha:selected?.95:.64];
    self.accessibilityTraits=UIAccessibilityTraitButton|(selected?UIAccessibilityTraitSelected:0);
}
- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted]; _disc.alpha=highlighted?.70:1;
}
@end

@interface SGAmbientGrid : UIView
- (void)reload;
@end
@implementation SGAmbientGrid {
    NSArray<UIButton *> *_buttons;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    NSArray *names = SGDSPAmbientSoundNames();
    NSArray *icons = @[@"cloud.rain", @"water.waves", @"wind", @"waveform", @"waveform.path", @"waveform.path.ecg"];
    NSMutableArray *buttons = [NSMutableArray array];
    for (NSInteger i=0; i<(NSInteger)names.count; i++) {
        SGAmbientSoundButton *b=[[SGAmbientSoundButton alloc] initWithName:SGL(names[i]) symbol:icons[i]];
        b.tag=i; b.accessibilityIdentifier=[NSString stringWithFormat:@"ambient-sound-%ld",(long)i];
        [b addTarget:self action:@selector(pick:) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:b]; [buttons addObject:b];
    }
    _buttons = buttons; [self reload]; return self;
}
- (NSInteger)columnsFor:(CGFloat)width { return width < 285 || UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory) ? 2 : 3; }
- (CGFloat)heightForButtonWidth:(CGFloat)width {
    CGFloat diameter=MIN(70,MAX(1,width*.68));
    CGFloat caption=MAX(28,[UIFontMetrics.defaultMetrics scaledValueForValue:28]);
    return 4+diameter+7+caption;
}
- (CGSize)sizeThatFits:(CGSize)size {
    UIEdgeInsets m=self.layoutMargins; CGFloat w=MAX(1,size.width-m.left-m.right);
    NSInteger cols=[self columnsFor:w], rows=((NSInteger)_buttons.count+cols-1)/cols;
    CGFloat bw=MAX(1,(w-(cols-1)*8)/cols), bh=[self heightForButtonWidth:bw];
    return CGSizeMake(size.width,8+rows*bh+(rows-1)*5+8);
}
- (void)layoutSubviews {
    [super layoutSubviews]; UIEdgeInsets m=self.layoutMargins; CGFloat w=MAX(1,self.bounds.size.width-m.left-m.right);
    NSInteger cols=[self columnsFor:w]; CGFloat bw=MAX(1,(w-(cols-1)*8)/cols), bh=[self heightForButtonWidth:bw];
    BOOL rtl=self.effectiveUserInterfaceLayoutDirection==UIUserInterfaceLayoutDirectionRightToLeft;
    for (UIButton *b in _buttons) {
        NSInteger col=b.tag%cols;
        if (rtl) col=cols-1-col;
        b.frame=CGRectMake(m.left+col*(bw+8),8+(b.tag/cols)*(bh+5),bw,bh);
    }
}
- (void)pick:(UIButton *)button {
    // Choice changes only the existing stored sound. Never starts playback or selects another DSP effect.
    SGDSPSetNumber(SGKeyDSPAmbientSound, button.tag); [self reload];
}
- (void)reload {
    NSInteger chosen=(NSInteger)SGDSPNumber(SGKeyDSPAmbientSound);
    for (SGAmbientSoundButton *button in _buttons) [button showSelection:button.tag==chosen];
}
@end

@interface SGAmbientPage : SGModPage
@property (nonatomic, strong) SGAmbientGrid *grid;
@end
@implementation SGAmbientPage
- (void)viewDidLoad {
    [super viewDidLoad]; self.grid=[SGAmbientGrid new]; [self leadWithPreview:self.grid below:nil];
}
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; [self.grid reload]; }
@end

UIViewController *SGAmbientSettingsPage(void) {
    SGModRow *on=SGAppliesAtOnce(SGOptionRow(@"Ambient sound", @"Rain, waves or noise under the music", SGKeyDSPAmbient));
    on.changed=^(BOOL value){ SGDSPSetSwitch(SGKeyDSPAmbient,value); };
    SGModRow *level=SGSliderRow(@"Level",nil,0,100,1,^double { return SGDSPNumber(SGKeyDSPAmbientLevel); },
        ^(double value){ SGDSPSetNumber(SGKeyDSPAmbientLevel,value); },
        ^NSString *(double value){ return [NSString stringWithFormat:@"%.0f%%",value]; });
    level.appliesAtOnce=YES;
    SGModRow *master=SGStatRow(@"Audio effects",^NSString *{ return SGDSPSwitch(SGKeyDSP)?@"On":@"Off"; });
    return [[SGAmbientPage alloc] initWithTitle:@"Ambient sound" intro:nil sections:@[
        SGSection(@"Sound",@[on,level]),
        SGNotedSection(nil,@[master],@"Ambient mixing follows the Audio effects switch and the music. Choosing a sound here does not start playback.")
    ] footer:nil];
}

#pragma mark - quick controls

@interface SGAmbientQuickNavigation : UINavigationController
@end
@implementation SGAmbientQuickNavigation
- (void)closeQuick { [self dismissViewControllerAnimated:YES completion:nil]; }
@end

UIViewController *SGAmbientQuickController(void) {
    UIViewController *page = SGAmbientSettingsPage();
    SGAmbientQuickNavigation *nav = [[SGAmbientQuickNavigation alloc] initWithRootViewController:page];
    page.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:nav action:@selector(closeQuick)];
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    SGPresentDark(nav);
    return nav;
}

void SGAmbientPresentQuickControls(void) {
    SGPresentAfterMenu(SGAmbientQuickController());
}

UIMenu *SGAmbientQuickMenu(void (^openSettings)(void)) {
    BOOL on=SGDSPSwitch(SGKeyDSPAmbient), master=SGDSPSwitch(SGKeyDSP);
    UIAction *toggle=[UIAction actionWithTitle:SGL(on?@"Off":@"On") image:[UIImage systemImageNamed:@"power"]
                                 identifier:@"spotifyglass.ambient.toggle" handler:^(__unused UIAction *a){
        // Recheck, since another settings page or a preset may have changed the gate.
        BOOL current=SGDSPSwitch(SGKeyDSPAmbient);
        if (current || SGDSPSwitch(SGKeyDSP)) SGDSPSetSwitch(SGKeyDSPAmbient,!current);
    }];
    if (!on && !master) { toggle.attributes=UIMenuElementAttributesDisabled; toggle.subtitle=SGL(@"Audio effects"); }
    NSArray *names=SGDSPAmbientSoundNames(); NSMutableArray *sounds=[NSMutableArray array];
    NSInteger selected=(NSInteger)SGDSPNumber(SGKeyDSPAmbientSound);
    for (NSInteger i=0;i<(NSInteger)names.count;i++){
        UIAction *a=[UIAction actionWithTitle:SGL(names[i]) image:nil identifier:nil handler:^(__unused UIAction *action){SGDSPSetNumber(SGKeyDSPAmbientSound,i);}];
        a.state=i==selected?UIMenuElementStateOn:UIMenuElementStateOff; [sounds addObject:a];
    }
    UIMenu *sound=[UIMenu menuWithTitle:SGL(@"Sound") children:sounds]; sound.subtitle=SGL(names[(NSUInteger)MAX(0,MIN((NSInteger)names.count-1,selected))]);
    NSMutableArray *levels=[NSMutableArray array]; double level=SGDSPNumber(SGKeyDSPAmbientLevel);
    for (NSNumber *n in @[@0,@10,@25,@50,@75,@100]){
        UIAction *a=[UIAction actionWithTitle:[NSString stringWithFormat:@"%@%%",n] image:nil identifier:nil handler:^(__unused UIAction *action){SGDSPSetNumber(SGKeyDSPAmbientLevel,n.doubleValue);}];
        a.state=level==n.doubleValue?UIMenuElementStateOn:UIMenuElementStateOff;[levels addObject:a];
    }
    UIMenu *volume=[UIMenu menuWithTitle:SGL(@"Level") children:levels]; volume.subtitle=[NSString stringWithFormat:@"%.0f%%",level];
    UIAction *settings=[UIAction actionWithTitle:SGL(@"Open Settings") image:[UIImage systemImageNamed:@"slider.horizontal.3"] identifier:@"spotifyglass.ambient.settings"
                                             handler:^(__unused UIAction *a){ if(openSettings)openSettings();else SGAmbientPresentQuickControls(); }];
    UIMenu *menu=[UIMenu menuWithTitle:SGL(@"Ambient sound") image:[UIImage systemImageNamed:@"waveform.path"] identifier:@"spotifyglass.ambient.menu" options:0 children:@[toggle,sound,volume,settings]];
    menu.subtitle=SGL(SGAmbientSummary()); return menu;
}
