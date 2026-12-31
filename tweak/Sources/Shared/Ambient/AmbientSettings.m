#import "AmbientSettings.h"
#import "AmbientStandalone.h"
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"
#import "Shared/AudioEffects/AudioEffects.h"

NSString *SGAmbientSummary(void) {
    if (!SGAmbientStandaloneRunning() && (!SGDSPSwitch(SGKeyDSP) || !SGDSPSwitch(SGKeyDSPAmbient))) return @"Off";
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
    SGDSPSetNumber(SGKeyDSPAmbientSound, button.tag); SGAmbientStandaloneRefresh(); [self reload];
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
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(standaloneChanged) name:SGAmbientStandaloneDidChange object:nil];
}
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; [self.grid reload]; }
- (void)standaloneChanged { [self.tableView reloadData]; [self refreshVisibility]; }
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
@end

UIViewController *SGAmbientSettingsPage(void) {
    SGModRow *on=SGAppliesAtOnce(SGOptionRow(@"Ambient sound", @"Rain, waves or noise under the music", SGKeyDSPAmbient));
    on.changed=^(BOOL value){ SGDSPSetSwitch(SGKeyDSPAmbient,value); SGAmbientStandaloneRefresh(); };
    SGModRow *level=SGSliderRow(@"Level",nil,0,100,1,^double { return SGDSPNumber(SGKeyDSPAmbientLevel); },
        ^(double value){ SGDSPSetNumber(SGKeyDSPAmbientLevel,value); SGAmbientStandaloneRefresh(); },
        ^NSString *(double value){ return [NSString stringWithFormat:@"%.0f%%",value]; });
    level.appliesAtOnce=YES;
    SGModRow *master=SGStatRow(@"Audio effects",^NSString *{ return SGDSPSwitch(SGKeyDSP)?@"On":@"Off"; });
    SGModRow *standalone=SGStatActionRow(@"Standalone sound", nil, ^NSString *{return SGAmbientStandaloneRunning()?@"Stop":@"Start";}, ^{
        if(SGAmbientStandaloneRunning()){SGAmbientStandaloneStop();return;}
        NSError *error=nil;if(SGAmbientStandaloneStart(&error))return;
        UIAlertController *alert=[UIAlertController alertControllerWithTitle:SGL(@"Ambient sound") message:error.localizedDescription preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:SGL(@"OK") style:UIAlertActionStyleCancel handler:nil]]; SGPresentDark(alert);
        [SGTopController() presentViewController:alert animated:YES completion:nil];
    });
    SGWithSymbol(standalone,@"power");
    NSArray<NSNumber *> *durations=@[@0,@15,@30,@60,@120];
    NSDateComponentsFormatter *formatter=[NSDateComponentsFormatter new];formatter.unitsStyle=NSDateComponentsFormatterUnitsStyleShort;
    formatter.allowedUnits=NSCalendarUnitHour|NSCalendarUnitMinute;
    NSMutableArray *names=[NSMutableArray arrayWithObject:SGL(@"Off")];
    for(NSNumber *minutes in [durations subarrayWithRange:NSMakeRange(1,durations.count-1)])
        [names addObject:[formatter stringFromTimeInterval:minutes.integerValue*60]?:minutes.stringValue];
    SGModRow *timer=SGMenuRow(@"Sleep Timer",names,^NSString *{
        NSUInteger index=[durations indexOfObject:@(SGAmbientStandaloneTimerMinutes())];return names[index==NSNotFound?0:index];
    },^(NSInteger index){if(index>=0&&index<(NSInteger)durations.count)SGAmbientStandaloneSetTimerMinutes(durations[(NSUInteger)index].integerValue);});
    SGWithSymbol(timer,@"moon");
    return [[SGAmbientPage alloc] initWithTitle:@"Ambient sound" intro:nil sections:@[
        SGSection(@"Sound",@[on,level]),
        SGNotedSection(nil,@[standalone,timer],@"Play ambient sound without playing music. Stops when you leave the app or lose audio output."),
        SGNotedSection(nil,@[master],@"Ambient mixing follows the Audio effects switch and the music. Choosing a sound here does not start playback.")
    ] footer:nil];
}
