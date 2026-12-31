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

@interface SGAmbientGrid : UIView
- (void)reload;
@end
@implementation SGAmbientGrid {
    NSArray<UIButton *> *_buttons;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    NSArray *names = SGDSPAmbientSoundNames();
    NSArray *icons = @[@"cloud.rain.fill", @"water.waves", @"wind", @"waveform", @"waveform.path", @"waveform.path.ecg"];
    NSArray *colors = @[@0x4C8DC8, @0x4EAAA0, @0x839CB1, @0xDEDFE7, @0xD18BBD, @0xB28E72];
    NSMutableArray *buttons = [NSMutableArray array];
    for (NSInteger i=0; i<(NSInteger)names.count; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        UIButtonConfiguration *c = UIButtonConfiguration.filledButtonConfiguration;
        c.title = SGL(names[i]); c.image = [UIImage systemImageNamed:icons[i] withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:26 weight:UIImageSymbolWeightMedium]];
        c.imagePlacement = NSDirectionalRectEdgeTop; c.imagePadding = 7; c.cornerStyle = UIButtonConfigurationCornerStyleFixed;
        c.background.cornerRadius = 14; c.baseBackgroundColor = SGColorRGB(0x28282C); c.baseForegroundColor = SGColorRGB([colors[i] integerValue]);
        c.contentInsets = NSDirectionalEdgeInsetsMake(6,5,6,5);
        b.configuration = c; b.tag = i; b.accessibilityIdentifier = [NSString stringWithFormat:@"ambient-sound-%ld",(long)i];
        b.titleLabel.adjustsFontSizeToFitWidth = YES; b.titleLabel.minimumScaleFactor = 0.7;
        [b addTarget:self action:@selector(pick:) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:b]; [buttons addObject:b];
    }
    _buttons = buttons; [self reload]; return self;
}
- (NSInteger)columnsFor:(CGFloat)width { return width < 285 || UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory) ? 2 : 3; }
- (CGSize)sizeThatFits:(CGSize)size {
    UIEdgeInsets m=self.layoutMargins; NSInteger cols=[self columnsFor:size.width-m.left-m.right];
    NSInteger rows=((NSInteger)_buttons.count+cols-1)/cols;
    return CGSizeMake(size.width, 8 + rows*76 + (rows-1)*8 + 8);
}
- (void)layoutSubviews {
    [super layoutSubviews]; UIEdgeInsets m=self.layoutMargins; CGFloat w=MAX(1,self.bounds.size.width-m.left-m.right);
    NSInteger cols=[self columnsFor:w]; CGFloat bw=MAX(1,(w-(cols-1)*8)/cols);
    for (UIButton *b in _buttons) b.frame=CGRectMake(m.left+(b.tag%cols)*(bw+8),8+(b.tag/cols)*84,bw,76);
}
- (void)pick:(UIButton *)button {
    // Choice changes only the existing stored sound. Never starts playback or selects another DSP effect.
    SGDSPSetNumber(SGKeyDSPAmbientSound, button.tag); [self reload];
}
- (void)reload {
    NSInteger chosen=(NSInteger)SGDSPNumber(SGKeyDSPAmbientSound);
    for (UIButton *button in _buttons) {
        BOOL selected=button.tag==chosen; UIButtonConfiguration *c=button.configuration;
        c.background.strokeWidth=selected?2:0; c.background.strokeColor=SGAccentMark();
        c.baseBackgroundColor=selected?[SGAccentMark() colorWithAlphaComponent:.15]:SGColorRGB(0x28282C);
        button.configuration=c; button.accessibilityTraits=UIAccessibilityTraitButton|(selected?UIAccessibilityTraitSelected:0);
    }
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
    UIAction *toggle=[UIAction actionWithTitle:SGL(on?@"Off":@"On") image:[UIImage systemImageNamed:on?@"stop.fill":@"play.fill"]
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
