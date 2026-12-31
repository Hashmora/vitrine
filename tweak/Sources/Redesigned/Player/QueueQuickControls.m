#import "QueueQuickControls.h"
#import "Core/SGCore.h"
#import <math.h>

SGRQueueQuickState SGRQueueQuickStateFor(SGRQueueQuickInput input){
    SGRQueueQuickState result={.repeat=-1};
    if(input.trusted){
        result.active[SGRQueueQuickShuffle]=input.shuffleOn;
        result.enabled[SGRQueueQuickShuffle]=input.shuffleAllowed;
        result.repeat=input.repeatTrack?2:input.repeatContext?1:0;
        result.active[SGRQueueQuickRepeat]=result.repeat>0;
        result.enabled[SGRQueueQuickRepeat]=input.repeatAllowed;
        result.autoMixKnown=input.mixKnown;
        result.active[SGRQueueQuickAutoMix]=input.mixKnown&&input.mixConfigured;
        result.enabled[SGRQueueQuickInfinity]=input.autoplayKnown;
        result.active[SGRQueueQuickInfinity]=input.autoplayKnown&&input.autoplayOn;
    }
    result.active[SGRQueueQuickNight]=input.nativeTimer||input.ownTimer;
    result.enabled[SGRQueueQuickNight]=input.currentTrack&&!input.nativeTimer&&
        (input.ownEndOfTrack||(!input.ownTimer&&input.validDuration));
    return result;
}
NSString *SGRQueueTimeLabel(id value){
    if(![value isKindOfClass:NSString.class]&&![value isKindOfClass:NSNumber.class])return nil;
    NSScanner *scanner=[NSScanner scannerWithString:[value description]];long long ms=0;
    if(![scanner scanLongLong:&ms]||!scanner.isAtEnd||ms<1000||ms>86400000)return nil;
    long long seconds=ms/1000;return [NSString stringWithFormat:@"%lld:%02lld",seconds/60,seconds%60];
}
NSTimeInterval SGRQueueRowEntryDelay(NSUInteger index){return MIN(index,6)*.035;}
void SGRQueueResetEntry(UICollectionViewCell *cell){[cell.contentView.layer removeAllAnimations];cell.contentView.alpha=1;cell.contentView.transform=CGAffineTransformIdentity;}
void SGRQueueAnimateEntry(UICollectionViewCell *cell,NSUInteger index,BOOL reduceMotion){
    SGRQueueResetEntry(cell);if(reduceMotion)return;
    cell.contentView.alpha=0;cell.contentView.transform=CGAffineTransformMakeTranslation(0,9);
    [UIView animateWithDuration:.24 delay:SGRQueueRowEntryDelay(index) options:UIViewAnimationOptionCurveEaseOut|UIViewAnimationOptionAllowUserInteraction|UIViewAnimationOptionBeginFromCurrentState animations:^{
        cell.contentView.alpha=1;cell.contentView.transform=CGAffineTransformIdentity;
    } completion:nil];
}
@interface SGRQueueQuickControls ()
@property(nonatomic,strong)UIScrollView *scroll;
@property(nonatomic,strong)NSArray<UIButton*> *buttons;
@property(nonatomic,strong)UIImageView *art;
@property(nonatomic,strong)UILabel *titleText,*artistText;
@end
@implementation SGRQueueQuickControls
- (instancetype)initWithFrame:(CGRect)frame{
    if(!(self=[super initWithFrame:frame]))return nil;
    _margin=12;_accent=UIColor.systemPinkColor;
    _art=[UIImageView new];_art.contentMode=UIViewContentModeScaleAspectFill;_art.clipsToBounds=YES;_art.layer.cornerRadius=9;
    _titleText=[UILabel new];_titleText.font=[UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];_titleText.textColor=UIColor.whiteColor;_titleText.adjustsFontForContentSizeCategory=YES;_titleText.lineBreakMode=NSLineBreakByTruncatingTail;
    _artistText=[UILabel new];_artistText.font=[UIFont preferredFontForTextStyle:UIFontTextStyleCaption1];_artistText.textColor=[UIColor colorWithWhite:1 alpha:.63];_artistText.adjustsFontForContentSizeCategory=YES;_artistText.lineBreakMode=NSLineBreakByTruncatingTail;
    _scroll=[UIScrollView new];_scroll.showsHorizontalScrollIndicator=NO;_scroll.alwaysBounceHorizontal=NO;
    _scroll.contentInsetAdjustmentBehavior=UIScrollViewContentInsetAdjustmentNever;
    for(UIView *v in @[_art,_titleText,_artistText,_scroll])[self addSubview:v];
    NSMutableArray *buttons=[NSMutableArray array];
    __weak typeof(self) weak=self;
    for(NSInteger i=0;i<SGRQueueQuickCount;i++){
        UIButton *b=[UIButton buttonWithConfiguration:UIButtonConfiguration.filledButtonConfiguration primaryAction:[UIAction actionWithHandler:^(UIAction*a){[weak chooseControl:i];}]];
        b.tag=i;b.accessibilityIdentifier=[NSString stringWithFormat:@"queue.control.%ld",(long)i];[_scroll addSubview:b];[buttons addObject:b];
    }
    _buttons=buttons;[self refresh];return self;
}
- (CGFloat)heightForRoom:(CGFloat)room{return room>=170?98:room>=96?50:0;}
- (void)setMargin:(CGFloat)margin{_margin=MAX(0,margin);[self setNeedsLayout];}
- (void)setAccent:(UIColor*)accent{if([_accent isEqual:accent])return;_accent=accent?:UIColor.systemPinkColor;[self refresh];}
- (void)setState:(SGRQueueQuickState)state{
    BOOL same=state.repeat==_state.repeat&&state.autoMixKnown==_state.autoMixKnown;
    for(NSInteger i=0;i<SGRQueueQuickCount;i++)same= same&&state.enabled[i]==_state.enabled[i]&&state.active[i]==_state.active[i];
    if(same)return;_state=state;[self refresh];
}
- (void)setTrackTitle:(NSString*)title artist:(NSString*)artist image:(UIImage*)image{
    self.titleText.text=title.length?title:SGL(@"Now Playing");self.artistText.text=artist;[self setTrackImage:image];
}
- (void)setTrackImage:(UIImage*)image{self.art.image=image?:[UIImage systemImageNamed:@"music.note"];self.art.tintColor=UIColor.secondaryLabelColor;self.art.backgroundColor=[UIColor colorWithWhite:1 alpha:.08];}
- (BOOL)chooseControl:(SGRQueueQuickControl)control{
    if(control<0||control>=SGRQueueQuickCount||!self.state.enabled[control]||!self.chosen)return NO;
    self.chosen(control);return YES;
}
- (void)refresh{
    NSArray *names=@[SGL(@"Shuffle"),SGL(@"Repeat"),SGL(@"AutoMix"),SGL(@"Autoplay"),SGL(@"Sleep Timer")];
    NSArray *glyphs=@[@"shuffle",self.state.repeat==2?@"repeat.1":@"repeat",@"waveform.path",@"infinity",@"moon.zzz"];
    for(NSInteger i=0;i<self.buttons.count;i++){
        UIButton *b=self.buttons[i];BOOL active=self.state.active[i],enabled=self.state.enabled[i];
        UIButtonConfiguration *c=UIButtonConfiguration.filledButtonConfiguration;
        c.image=[UIImage systemImageNamed:glyphs[i] withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:18 weight:UIFontWeightSemibold]];
        c.contentInsets=NSDirectionalEdgeInsetsMake(5,1,5,1);
        c.cornerStyle=UIButtonConfigurationCornerStyleCapsule;
        c.baseBackgroundColor=active?[self.accent colorWithAlphaComponent:.29]:[UIColor colorWithWhite:1 alpha:.09];
        c.baseForegroundColor=active?self.accent:[UIColor colorWithWhite:1 alpha:enabled?.94:.45];
        b.configuration=c;
        // The AutoMix pill is explicitly a setting readout, not a way to enable streaming access.
        b.enabled=enabled;b.accessibilityLabel=names[i];
        b.accessibilityValue=i==SGRQueueQuickAutoMix?(self.state.autoMixKnown?SGL(active?@"On":@"Off"):SGL(@"Unknown")):
            enabled?SGL(i==SGRQueueQuickRepeat&&self.state.repeat==2?@"This Song":active?@"On":@"Off"):SGL(@"Unavailable");
        b.accessibilityTraits=UIAccessibilityTraitButton|(active?UIAccessibilityTraitSelected:0)|(!enabled?UIAccessibilityTraitNotEnabled:0);
    }
}
- (void)layoutSubviews{
    [super layoutSubviews];CGFloat w=self.bounds.size.width,h=self.bounds.size.height,m=MIN(self.margin,w/4);
    BOOL hasHeader=h>=80,rtl=self.effectiveUserInterfaceLayoutDirection==UIUserInterfaceLayoutDirectionRightToLeft;
    for(UIView*v in @[_art,_titleText,_artistText])v.hidden=!hasHeader;
    CGFloat header=hasHeader?47:0,inner=MAX(0,w-2*m);
    if(hasHeader){
        _art.frame=CGRectMake(rtl?w-m-36:m,3,36,36);
        CGFloat tx=rtl?m:m+44,tw=MAX(0,inner-44);
        _titleText.frame=CGRectMake(tx,2,tw,21);_artistText.frame=CGRectMake(tx,23,tw,18);
        _titleText.textAlignment=_artistText.textAlignment=rtl?NSTextAlignmentRight:NSTextAlignmentLeft;
    }
    _scroll.frame=CGRectMake(m,header,inner,MAX(0,MIN(44,h-header)));
    CGFloat gap=6,bw=MAX(44,(inner-gap*4)/5),content=bw*5+gap*4;
    for(NSInteger i=0;i<SGRQueueQuickCount;i++){
        CGFloat x=(rtl?SGRQueueQuickCount-1-i:i)*(bw+gap);
        self.buttons[i].frame=CGRectMake(x,0,bw,MIN(44,_scroll.bounds.size.height));
    }
    _scroll.contentSize=CGSizeMake(content,_scroll.bounds.size.height);
}
@end
