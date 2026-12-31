#import "AmbientSettings.h"
#import "AmbientStandalone.h"
#import "AmbientScenes.h"
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"
#import "Shared/AudioEffects/AudioEffects.h"

NSString *SGAmbientSummary(void) {
    if (!SGAmbientStandaloneRunning() && (!SGDSPSwitch(SGKeyDSP) || !SGDSPSwitch(SGKeyDSPAmbient))) return @"Off";
    if(SGAmbientStandaloneRunning()&&SGAmbientSceneNow()!=SGAmbientSingle)return SGAmbientSceneNames()[SGAmbientSceneNow()];
    NSArray *names = SGDSPAmbientSoundNames();
    return names[(NSUInteger)MAX(0, MIN((NSInteger)names.count-1, (NSInteger)SGDSPNumber(SGKeyDSPAmbientSound)))];
}

@interface SGAmbientGrid : UIView
@property(nonatomic,copy) void (^picked)(void);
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
    SGAmbientSetScene(SGAmbientSingle); SGDSPSetNumber(SGKeyDSPAmbientSound, button.tag); SGAmbientStandaloneRefresh(); [self reload];
    if(self.picked)self.picked();
}
- (void)reload {
    uint8_t weights[6];SGAmbientSceneWeights(weights);
    for (UIButton *button in _buttons) {
        BOOL selected=weights[button.tag]>0; UIButtonConfiguration *c=button.configuration;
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
    __weak typeof(self) weak=self;self.grid.picked=^{[weak refreshVisibility];[weak.tableView reloadData];};
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(standaloneChanged) name:SGAmbientStandaloneDidChange object:nil];
}
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; [self.grid reload]; }
- (void)standaloneChanged { [self.grid reload]; [self.tableView reloadData]; [self refreshVisibility]; }
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
@end

// The scene cards contain original symbols on a colored field, not external artwork.
static UIImage *scenePicture(NSInteger i,CGSize size) {
    NSArray *symbols=@[@"waveform",@"cloud.rain.fill",@"water.waves",@"moon.stars.fill",@"slider.horizontal.3"];
    NSArray *colors=@[@0x536375,@0x456F9D,@0x397969,@0x75617B,@0x826D54];
    i=MAX(0,MIN(4,i));
    return [[[UIGraphicsImageRenderer alloc]initWithSize:size] imageWithActions:^(UIGraphicsImageRendererContext *ctx){
        [SGColorRGB([colors[i] integerValue]) setFill];[ctx fillRect:CGRectMake(0,0,size.width,size.height)];
        UIImage *icon=[[UIImage systemImageNamed:symbols[i] withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:MIN(size.width,size.height)*.45 weight:UIImageSymbolWeightMedium]] imageWithTintColor:UIColor.whiteColor renderingMode:UIImageRenderingModeAlwaysOriginal];
        [icon drawAtPoint:CGPointMake((size.width-icon.size.width)/2,(size.height-icon.size.height)/2)];
    }];
}

UIViewController *SGAmbientSettingsPage(void) {
    __block __weak SGAmbientPage *weakPage=nil;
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
    SGWithSymbol(standalone,@"play.circle");
    NSArray<NSNumber *> *durations=@[@0,@15,@30,@60,@120];
    NSDateComponentsFormatter *formatter=[NSDateComponentsFormatter new];formatter.unitsStyle=NSDateComponentsFormatterUnitsStyleShort;
    formatter.allowedUnits=NSCalendarUnitHour|NSCalendarUnitMinute;
    NSMutableArray *names=[NSMutableArray arrayWithObject:SGL(@"Off")];
    for(NSNumber *minutes in [durations subarrayWithRange:NSMakeRange(1,durations.count-1)])
        [names addObject:[formatter stringFromTimeInterval:minutes.integerValue*60]?:minutes.stringValue];
    SGModRow *timer=SGMenuRow(@"Sleep Timer",names,^NSString *{
        NSUInteger index=[durations indexOfObject:@(SGAmbientStandaloneTimerMinutes())];return names[index==NSNotFound?0:index];
    },^(NSInteger index){if(index>=0&&index<(NSInteger)durations.count)SGAmbientStandaloneSetTimerMinutes(durations[(NSUInteger)index].integerValue);});
    SGModRow *scene=SGPictureRow(@"Scene",SGAmbientSceneNames(),^NSInteger{return SGAmbientSceneNow();},^(NSInteger index){
        SGAmbientSetScene((SGAmbientScene)index);SGAmbientStandaloneRefresh();[weakPage.grid reload];[weakPage refreshVisibility];
    },^UIImage *(NSInteger index,CGSize size){return scenePicture(index,size);});
    scene.appliesAtOnce=YES;
    NSMutableArray *layers=[NSMutableArray array];
    NSArray *soundNames=SGDSPAmbientSoundNames();
    for(NSInteger i=0;i<6;i++){
        SGModRow *layer=SGSliderRow(soundNames[i],nil,0,100,1,^double {uint8_t w[6];SGAmbientCustomWeights(w);return w[i];},
            ^(double value){SGAmbientSetCustomLayer(i,(NSInteger)lround(value));SGAmbientStandaloneRefresh();[weakPage.grid reload];},
            ^NSString *(double value){return [NSString stringWithFormat:@"%.0f%%",value];});
        layer.appliesAtOnce=YES;layer.visible=^BOOL{return SGAmbientSceneNow()==SGAmbientCustom;};[layers addObject:layer];
    }
    SGAmbientPage *made=[[SGAmbientPage alloc] initWithTitle:@"Ambient sound" intro:nil sections:@[
        SGSection(@"Sound",@[on,level]),
        SGNotedSection(nil,@[standalone,timer],@"Play ambient sound without playing music. Stops when you leave the app or lose audio output."),
        SGNotedSection(@"Scene",@[scene],@"Scenes and layers apply only to standalone sound. Choosing an individual sound returns to Single sound."),
        SGSection(@"Layers",layers),
        SGNotedSection(nil,@[master],@"Ambient mixing follows the Audio effects switch and the music. Choosing a sound here does not start playback.")
    ] footer:nil];weakPage=made;return made;
}
