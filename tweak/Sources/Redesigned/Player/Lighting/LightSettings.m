#import "LightZones.h"
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"
#import "Shared/PreviewArtwork/SGPreviewArtwork.h"

// The real album metadata is a proper name, not a localisable UI string.
static NSString *const SGRLightSampleTitle = @"Starboy";
static NSString *const SGRLightSampleArtist = @"The Weeknd";

@interface SGRLightPreview : UIView
@property(nonatomic) SGRLightZone selection;
@property(nonatomic,copy) void (^selected)(SGRLightZone zone);
- (void)reload;
@end
@implementation SGRLightPreview {
    UIView *_phone,*_cover;
    CAGradientLayer *_coverFill;
    UILabel *_title,*_subtitle;
    UIImageView *_mark,*_coverImage,*_play,*_back,*_forward;
    SGRLightDecoration *_lights;
    NSArray<UIButton *> *_buttons,*_targets;
}
static UIImageView *icon(NSString *symbol,CGFloat size){
    UIImageView *v=[[UIImageView alloc]initWithImage:[UIImage systemImageNamed:symbol withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:size weight:UIImageSymbolWeightMedium]]];
    v.contentMode=UIViewContentModeCenter;v.tintColor=UIColor.whiteColor;return v;
}
- (instancetype)initWithFrame:(CGRect)frame{
    if(!(self=[super initWithFrame:frame]))return nil;
    _phone=[UIView new];_phone.backgroundColor=SGColorRGB(0x171A24);_phone.layer.cornerRadius=24;_phone.layer.cornerCurve=kCACornerCurveContinuous;_phone.clipsToBounds=YES;[self addSubview:_phone];
    _lights=[SGRLightDecoration new];_lights.artworkColor=SGColorRGB(0x85B3EF);_lights.motionAllowed=YES;[_phone addSubview:_lights];
    _cover=[UIView new];_cover.layer.cornerRadius=9;_cover.clipsToBounds=YES;[_phone addSubview:_cover];
    _coverFill=[CAGradientLayer layer];_coverFill.colors=@[(id)SGColorRGB(0x2F4D83).CGColor,(id)SGColorRGB(0x8B6BBD).CGColor];_coverFill.startPoint=CGPointZero;_coverFill.endPoint=CGPointMake(1,1);[_cover.layer addSublayer:_coverFill];
    _mark=icon(@"music.note",27);[_cover addSubview:_mark];
    _coverImage=[[UIImageView alloc]initWithImage:SGPreviewCachedArtwork(SGPreviewStarboyArtwork)];
    _coverImage.contentMode=UIViewContentModeScaleAspectFill;
    _coverImage.clipsToBounds=YES;[_cover addSubview:_coverImage];
    __weak typeof(self) weakPreview=self;
    SGPreviewLoadArtwork(SGPreviewStarboyArtwork,^(UIImage *art){
        SGRLightPreview *preview=weakPreview;
        if(!preview||!art)return;
        preview->_coverImage.image=art;preview->_mark.hidden=YES;
        // Sample an average colour from the same real, illustrative album cover.
        uint8_t sample[4]={0};
        CGColorSpaceRef space=CGColorSpaceCreateDeviceRGB();
        CGContextRef context=CGBitmapContextCreate(sample,1,1,8,4,space,kCGImageAlphaPremultipliedLast|kCGBitmapByteOrder32Big);
        if(context&&art.CGImage){
            CGContextSetInterpolationQuality(context,kCGInterpolationHigh);
            CGContextDrawImage(context,CGRectMake(0,0,1,1),art.CGImage);
            CGFloat largest=MAX(sample[0],MAX(sample[1],sample[2]));
            CGFloat gain=largest>0?MAX(1.,190./largest):1.;
            preview->_lights.artworkColor=[UIColor colorWithRed:MIN(255.,sample[0]*gain)/255. green:MIN(255.,sample[1]*gain)/255. blue:MIN(255.,sample[2]*gain)/255. alpha:1];
            [preview->_lights reload];
        }
        if(context)CGContextRelease(context);CGColorSpaceRelease(space);
    });
    _title=[UILabel new];_title.text=SGRLightSampleTitle;_title.font=[UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];_title.textColor=UIColor.whiteColor;_title.textAlignment=NSTextAlignmentCenter;_title.adjustsFontSizeToFitWidth=YES;[_phone addSubview:_title];
    _subtitle=[UILabel new];_subtitle.text=SGRLightSampleArtist;_subtitle.font=[UIFont systemFontOfSize:10];_subtitle.textColor=[UIColor colorWithWhite:1 alpha:.7];_subtitle.textAlignment=NSTextAlignmentCenter;_subtitle.adjustsFontSizeToFitWidth=YES;[_phone addSubview:_subtitle];
    _play=icon(@"pause.fill",24);_back=icon(@"backward.fill",15);_forward=icon(@"forward.fill",15);
    for(UIView *v in @[_back,_play,_forward])[_phone addSubview:v];
    NSMutableArray *buttons=[NSMutableArray array],*targets=[NSMutableArray array];
    NSArray *names=SGRLightZoneNames(),*symbols=@[@"rectangle.inset.filled",@"square.dashed",@"photo.fill",@"playpause"];
    for(NSInteger i=0;i<SGRLightZoneCount;i++){
        UIButton *b=[UIButton buttonWithType:UIButtonTypeSystem];UIButtonConfiguration *c=UIButtonConfiguration.tintedButtonConfiguration;
        c.title=SGL(names[i]);c.image=[UIImage systemImageNamed:symbols[i]];c.imagePadding=7;c.cornerStyle=UIButtonConfigurationCornerStyleMedium;c.titleAlignment=UIButtonConfigurationTitleAlignmentLeading;
        b.configuration=c;b.tag=i;b.contentHorizontalAlignment=UIControlContentHorizontalAlignmentLeading;b.accessibilityIdentifier=[NSString stringWithFormat:@"light-zone-%ld",(long)i];[b addTarget:self action:@selector(pick:) forControlEvents:UIControlEventTouchUpInside];[self addSubview:b];[buttons addObject:b];
        UIButton *hit=[UIButton buttonWithType:UIButtonTypeCustom];hit.tag=i;hit.isAccessibilityElement=NO;[hit addTarget:self action:@selector(pick:) forControlEvents:UIControlEventTouchUpInside];[_phone addSubview:hit];[targets addObject:hit];
    }
    _buttons=buttons;_targets=targets;self.accessibilityIdentifier=@"light-zone-preview";[self reload];return self;
}
- (CGSize)sizeThatFits:(CGSize)size{return CGSizeMake(size.width,248);}
- (void)layoutSubviews{
    [super layoutSubviews];UIEdgeInsets m=self.layoutMargins;CGFloat available=MAX(1,self.bounds.size.width-m.left-m.right),w=MIN(400,available);
    CGFloat x=m.left+(available-w)/2;BOOL rtl=self.effectiveUserInterfaceLayoutDirection==UIUserInterfaceLayoutDirectionRightToLeft;
    CGFloat pw=MIN(166,MAX(116,w*.45)),h=230,y=8,side=MIN(pw-28,113);_phone.frame=CGRectMake(rtl?x+w-pw:x,y,pw,h);_lights.frame=_phone.bounds;
    _cover.frame=CGRectMake((pw-side)/2,37,side,side);_coverFill.frame=_cover.bounds;_mark.frame=_cover.bounds;_coverImage.frame=_cover.bounds;
    _title.frame=CGRectMake(10,CGRectGetMaxY(_cover.frame)+10,pw-20,15);
    _subtitle.frame=CGRectMake(10,CGRectGetMaxY(_title.frame),pw-20,12);
    _play.frame=CGRectMake((pw-28)/2,191,28,28);_back.frame=CGRectMake(20,191,28,28);_forward.frame=CGRectMake(pw-48,191,28,28);
    _lights.artworkRect=_cover.frame;_lights.controlsRect=CGRectMake(12,187,pw-24,36);
    CGFloat bw=MAX(1,w-pw-12);
    for(UIButton *b in _buttons)b.frame=CGRectMake(rtl?x:x+pw+12,y+12+b.tag*51,bw,44);
    // Large non-overlapping targets let the silhouette select the same zones as its labels.
    _targets[SGRLightEdge].frame=CGRectMake(0,0,pw,37);
    _targets[SGRLightRim].frame=CGRectMake(0,37,pw,40);
    _targets[SGRLightArtwork].frame=CGRectMake(0,77,pw,MAX(44,CGRectGetMaxY(_cover.frame)-77));
    _targets[SGRLightControls].frame=CGRectMake(0,180,pw,50);
    [_lights reload];
}
- (void)pick:(UIButton *)b {self.selection=(SGRLightZone)b.tag;if(self.selected)self.selected(self.selection);}
- (void)setSelection:(SGRLightZone)selection{_selection=selection;[self reload];}
- (void)reload {
    [_lights reload];
    for(UIButton*b in _buttons){
        BOOL selected=b.tag==self.selection;SGRLightSpec spec=SGRLightRead(b.tag);
        UIButtonConfiguration*c=b.configuration;c.baseForegroundColor=selected?SGAccentMark():UIColor.whiteColor;
        c.background.strokeWidth=selected?2:0;c.background.strokeColor=SGAccentMark();
        c.baseBackgroundColor=selected?[SGAccentMark() colorWithAlphaComponent:.15]:SGColorRGB(0x28282C);b.configuration=c;
        b.accessibilityTraits=UIAccessibilityTraitButton|(selected?UIAccessibilityTraitSelected:0);
        b.accessibilityValue=SGL(spec.mode==SGRLightNone?@"None":spec.mode==SGRLightUniform?@"Uniform color":@"Artwork color");
    }
}
@end

@interface SGRLightPage:SGModPage
@property(nonatomic,strong)SGRLightPreview *preview;
@property(nonatomic)SGRLightZone selectedZone;
- (void)refreshZone;
@end
@implementation SGRLightPage
- (void)viewDidLoad{
    [super viewDidLoad];self.preview=[SGRLightPreview new];[self leadWithPreview:self.preview below:nil];
    __weak typeof(self) weak=self;self.preview.selected=^(SGRLightZone zone){weak.selectedZone=zone;[weak refreshZone];};
}
- (void)refreshZone{self.preview.selection=self.selectedZone;[self.tableView reloadData];[self refreshVisibility];}
- (void)viewWillAppear:(BOOL)animated{[super viewWillAppear:animated];[self.preview reload];}
@end

UIViewController *SGRLightSettingsPage(void){
    __block __weak SGRLightPage *weakPage=nil;
    void (^redraw)(void)=^{[weakPage.preview reload];};
    SGRLightSpec (^read)(void)=^SGRLightSpec{return SGRLightRead(weakPage.selectedZone);};
    void (^write)(SGRLightSpec)=^(SGRLightSpec s){SGRLightWrite(weakPage.selectedZone,s);redraw();};
    SGModRow *master=SGAppliesAtOnce(SGOptionRow(@"Light Zones",nil,SGRKeyLightZones));
    master.changed=^(BOOL on){SGRLightNotify();redraw();};
    NSArray *modes=@[@"None",@"Uniform color",@"Artwork color"];
    SGModRow *mode=SGMenuRow(@"Light mode",modes,^NSString *{return modes[read().mode];},^(NSInteger i){SGRLightSpec s=read();s.mode=i;write(s);[weakPage refreshZone];});
    SGModRow *color=SGStatActionRow(@"Light colour",nil,^NSString *{return [NSString stringWithFormat:@"#%06lX",(unsigned long)read().rgb];},^{
        SGRLightZone zone=weakPage.selectedZone;
        SGPickColor(@"Light colour",SGRLightRead(zone).rgb,^(NSInteger rgb){SGRLightSpec s=SGRLightRead(zone);s.rgb=rgb;SGRLightWrite(zone,s);[weakPage refreshZone];});
    });
    color.visible=^BOOL{return read().mode==SGRLightUniform;};
    SGModRow *brightness=SGSliderRow(@"Brightness",nil,0,100,1,^double{return read().intensity;},^(double v){SGRLightSpec s=read();s.intensity=lround(v);write(s);},^NSString*(double v){return [NSString stringWithFormat:@"%.0f%%",v];});
    SGModRow *spread=SGSliderRow(@"Glow spread",nil,0,100,1,^double{return read().spread;},^(double v){SGRLightSpec s=read();s.spread=lround(v);write(s);},^NSString*(double v){return [NSString stringWithFormat:@"%.0f%%",v];});
    SGModRow *pulse=SGMenuRow(@"Pulse",@[@"Off",@"On"],^NSString*{return read().pulse?@"On":@"Off";},^(NSInteger i){SGRLightSpec s=read();s.pulse=i==1;write(s);[weakPage refreshZone];});
    SGModRow *speed=SGSliderRow(@"Speed",nil,0,100,1,^double{return read().speed;},^(double v){SGRLightSpec s=read();s.speed=lround(v);write(s);},^NSString*(double v){return [NSString stringWithFormat:@"%.0f%%",v];});
    for(SGModRow*r in @[brightness,spread,pulse])r.visible=^BOOL{return read().mode!=SGRLightNone;};
    speed.visible=^BOOL{return read().mode!=SGRLightNone&&read().pulse;};
    SGModRow *reset=SGEraseRow(@"Reset zone",nil,^{SGRLightResetZone(weakPage.selectedZone);[weakPage refreshZone];});
    SGModRow *resetAll=SGEraseRow(@"Reset all zones",nil,^{SGRLightResetAll();[weakPage refreshZone];});
    SGRLightPage *page=[[SGRLightPage alloc]initWithTitle:@"Light Zones" intro:nil sections:@[
        SGNotedSection(nil,@[master],@"Lighting follows the redesigned player. Covered or unsupported screens stay unchanged."),
        SGNotedSection(@"Light Zones",@[mode,color,brightness,spread,pulse,speed],@"The pulse is decorative and not synchronized with music."),
        SGSection(nil,@[reset,resetAll])
    ] footer:nil];
    weakPage=page;return page;
}
