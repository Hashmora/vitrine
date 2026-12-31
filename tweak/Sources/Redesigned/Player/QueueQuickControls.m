#import "QueueQuickControls.h"
#import "Core/SGCore.h"
#import <math.h>
#import <objc/runtime.h>

SGRQueueQuickState SGRQueueQuickStateFor(SGRQueueQuickInput input){
    SGRQueueQuickState result={.repeat=-1};
    // Genuine readouts may be visible even when the account cannot change
    // them. Restrictions gate every action independently of their display.
    if(input.trusted||input.transportReported){
        result.transportKnown=YES;
        result.active[SGRQueueQuickShuffle]=input.shuffleOn;
        result.repeat=input.repeatTrack?2:input.repeatContext?1:0;
        result.active[SGRQueueQuickRepeat]=result.repeat>0;
        result.autoMixKnown=input.mixKnown;
        result.active[SGRQueueQuickAutoMix]=input.mixKnown&&input.mixConfigured;
    }
    if(input.trusted){
        result.enabled[SGRQueueQuickShuffle]=input.shuffleAllowed;
        result.enabled[SGRQueueQuickRepeat]=input.repeatAllowed;
    }
    // Autoplay is an account setting, with independent permission/reporting.
    result.autoplayKnown=input.autoplayKnown;
    result.active[SGRQueueQuickInfinity]=input.autoplayKnown&&input.autoplayOn;
    result.enabled[SGRQueueQuickInfinity]=input.autoplayKnown&&input.autoplayActionAllowed;
    result.active[SGRQueueQuickNight]=input.nativeTimer||input.ownTimer;
    result.enabled[SGRQueueQuickNight]=input.currentTrack&&!input.nativeTimer&&
        (input.ownEndOfTrack||(!input.ownTimer&&input.validDuration));
    return result;
}
BOOL SGRQueueAutoplayAllowed(BOOL nativeSetter, BOOL music, BOOL known){
    return nativeSetter&&music&&known;
}
BOOL SGRQueueAutoplaySectionVisible(BOOL known, BOOL hasNativeRows){
    // Retain the real account switch even before Spotify supplies a
    // recommendation row. It does not insert or fabricate any suggestion.
    return known||hasNativeRows;
}
NSString *SGRQueueForecastTitle(SGRQueueQuickState quick, BOOL futureSleep, BOOL currentSleep, BOOL autoplaySaveFailed, BOOL recommendationsReported, NSString *clock){
    if(futureSleep)return SGL(@"Scheduled end-of-track timer");
    if(currentSleep)return SGL(@"End-of-track timer");
    // Native repeat takes precedence over recommendations; never predict a
    // finite end while repeating, or fabricate the provider's future rows.
    if(quick.transportKnown&&quick.repeat==2)return SGL(@"Repeat one on");
    if(quick.transportKnown&&quick.repeat==1)return SGL(@"Repeat on");
    if(autoplaySaveFailed)return SGL(@"Autoplay was not saved");
    if(quick.autoplayKnown&&quick.active[SGRQueueQuickInfinity]){
        if(recommendationsReported)return SGL(@"Then Autoplay keeps it going");
        return [NSString stringWithFormat:@"%@ · %@",SGL(@"Autoplay"),SGL(@"On")];
    }
    if(quick.autoplayKnown&&clock.length)return [NSString stringWithFormat:SGL(@"Queue ends at %@"),clock];
    return SGL(@"Queue");
}
@implementation SGRQueueSleepPlan {
    NSArray<NSString*> *_sequence;
    NSString *_context;
    NSUInteger _cursor;
    NSTimeInterval _position,_duration,_tick,_readyAt;
    BOOL _progressed,_observedEnd;
}
static BOOL queueValidSample(NSTimeInterval position,NSTimeInterval duration,NSTimeInterval tick){
    return isfinite(position)&&isfinite(duration)&&isfinite(tick)&&duration>0&&position>=0&&position<=duration+.10;
}
- (instancetype)initWithSequence:(NSArray<NSString*> *)sequence context:(NSString *)context target:(NSString *)target position:(NSTimeInterval)position duration:(NSTimeInterval)duration tick:(NSTimeInterval)tick{
    if(!(self=[super init]))return nil;
    if(sequence.count<2||!context.length||!target.length||!queueValidSample(position,duration,tick)||
       [NSSet setWithArray:sequence].count!=sequence.count||![sequence containsObject:target]||[sequence.firstObject isEqual:target])return nil;
    for(NSString *token in sequence)if(![token isKindOfClass:NSString.class]||!token.length)return nil;
    _sequence=[sequence copy];_context=[context copy];_target=[target copy];_position=position;_duration=duration;_tick=tick;_decision=SGRQueueSleepWaiting;
    return self;
}
- (SGRQueueSleepDecision)observeSequence:(NSArray<NSString*> *)sequence context:(NSString *)context position:(NSTimeInterval)position duration:(NSTimeInterval)duration tick:(NSTimeInterval)tick eligible:(BOOL)eligible{
    if(_decision==SGRQueueSleepCancelled)return _decision;
    if(!eligible||![context isEqualToString:_context]||!sequence.count||!queueValidSample(position,duration,tick)||tick<_tick||tick-_tick>3)return _decision=SGRQueueSleepCancelled;
    NSUInteger index=[_sequence indexOfObject:sequence.firstObject];
    if(index==NSNotFound||index<_cursor||index>_cursor+1||
       ![sequence isEqualToArray:[_sequence subarrayWithRange:NSMakeRange(index,_sequence.count-index)]])return _decision=SGRQueueSleepCancelled;
    NSTimeInterval elapsed=tick-_tick;
    if(index!=_cursor){
        // No guessed completion from a clock: previous occurrence must
        // actually report continuous progress to its end before advancing.
        if(_decision==SGRQueueSleepReady||!_observedEnd||position>1.5)return _decision=SGRQueueSleepCancelled;
        _cursor=index;_progressed=NO;_observedEnd=NO;
        if([sequence.firstObject isEqualToString:_target]){_decision=SGRQueueSleepReady;_readyAt=tick;}
    }else{
        NSTimeInterval advanced=position-_position;
        if(fabs(duration-_duration)>.1||advanced<-.10||advanced>elapsed+.25)return _decision=SGRQueueSleepCancelled;
        if(advanced>.05)_progressed=YES;
        if(_progressed&&position>=duration-.05)_observedEnd=YES;
        if(_decision==SGRQueueSleepReady&&tick-_readyAt>2)return _decision=SGRQueueSleepCancelled;
    }
    _position=position;_duration=duration;_tick=tick;return _decision;
}
@end

NSTimeInterval SGRQueueDurationSeconds(id value){
    if(![value isKindOfClass:NSString.class]&&![value isKindOfClass:NSNumber.class])return -1;
    NSScanner *scanner=[NSScanner scannerWithString:[value description]];long long ms=0;
    if(![scanner scanLongLong:&ms]||!scanner.isAtEnd||ms<1000||ms>86400000)return -1;
    return ms/1000.;
}
NSString *SGRQueueTimeLabel(id value){
    NSTimeInterval duration=SGRQueueDurationSeconds(value);if(duration<0)return nil;
    long long seconds=(long long)duration;return [NSString stringWithFormat:@"%lld:%02lld",seconds/60,seconds%60];
}
NSTimeInterval SGRQueueRemainingSeconds(NSArray *durations){
    NSTimeInterval total=0;
    for(id value in durations){NSTimeInterval n=SGRQueueDurationSeconds(value);if(n<0)return -1;total+=n;}
    return total;
}
// One entry per finite queued occurrence. An unknown duration invalidates
// every subsequent clock, and repeat/paused/non-normal speed can disable all.
NSArray *SGRQueueProjectedEnds(NSArray *durations,NSTimeInterval currentLeft,NSDate *now,BOOL project){
    NSMutableArray *ends=[NSMutableArray arrayWithCapacity:durations.count];
    BOOL known=project&&now&&isfinite(currentLeft)&&currentLeft>=0;
    NSTimeInterval total=MAX(0,currentLeft);
    for(id value in durations){
        NSTimeInterval n=SGRQueueDurationSeconds(value);
        if(n<0)known=NO;
        if(known){total+=n;[ends addObject:[now dateByAddingTimeInterval:total]];}
        else [ends addObject:NSNull.null];
    }
    return ends;
}
NSTimeInterval SGRQueueRowEntryDelay(NSUInteger index){return MIN(index,7)*.043;}
static NSString *const kQueueEntryHold=@"vitrine.queue.entry.hold",*const kQueueEntry=@"vitrine.queue.entry";
void SGRQueueResetEntry(UICollectionViewCell *cell){
    [cell.layer removeAnimationForKey:kQueueEntryHold];[cell.layer removeAnimationForKey:kQueueEntry];
    [cell.layer removeAnimationForKey:@"opacity"];[cell.layer removeAnimationForKey:@"transform"];
    [UIView performWithoutAnimation:^{cell.alpha=1;cell.transform=CGAffineTransformIdentity;}];
}
void SGRQueuePrepareEntry(UICollectionViewCell *cell){
    if(!cell)return;
    SGRQueueResetEntry(cell);
    // Diffable UICollectionView layouts can overwrite cell.alpha between
    // willDisplay and the actual stage transition. A named presentation-layer
    // hold remains independent of layout's model alpha and preserves geometry.
    CABasicAnimation *hold=[CABasicAnimation animationWithKeyPath:@"opacity"];
    hold.fromValue=@0;hold.toValue=@0;hold.duration=.1;hold.fillMode=kCAFillModeBoth;
    hold.removedOnCompletion=NO;[cell.layer addAnimation:hold forKey:kQueueEntryHold];
}
void SGRQueueAnimateEntry(UICollectionViewCell *cell,NSUInteger index,BOOL reduceMotion){
    if(reduceMotion){SGRQueueResetEntry(cell);return;}
    SGRQueueResetEntry(cell);
    CABasicAnimation *fade=[CABasicAnimation animationWithKeyPath:@"opacity"];
    fade.fromValue=@0;fade.toValue=@1;fade.duration=.22;
    CABasicAnimation *rise=[CABasicAnimation animationWithKeyPath:@"transform.translation.y"];
    rise.fromValue=@10;rise.toValue=@0;rise.duration=.22;
    CAAnimationGroup *group=[CAAnimationGroup animation];group.animations=@[fade,rise];
    group.duration=.22;group.timingFunction=[CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    group.beginTime=[cell.layer convertTime:CACurrentMediaTime() fromLayer:nil]+SGRQueueRowEntryDelay(index);
    group.fillMode=kCAFillModeBackwards;group.removedOnCompletion=YES;
    [cell.layer addAnimation:group forKey:kQueueEntry];
}
// Preserve prominent colour details (a red jacket on a pale cover, for
// example) instead of averaging all pixels into an unrelated gray. A small
// histogram ignores isolated pixels and is cached per decoded image.
UIColor *SGRQueueArtworkAccent(UIImage *image) {
    if(!image.CGImage)return nil;
    static char key;id cached=objc_getAssociatedObject(image,&key);
    if(cached)return cached==NSNull.null?nil:cached;
    enum{side=24,bins=24};
    uint8_t pixels[side*side*4]={0};
    double weights[bins]={0},rr[bins]={0},gg[bins]={0},bb[bins]={0};
    NSUInteger counts[bins]={0},opaque=0;
    CGColorSpaceRef space=CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx=CGBitmapContextCreate(pixels,side,side,8,side*4,space,kCGImageAlphaPremultipliedLast|kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(space);
    UIColor *accent=nil;
    if(ctx){
        CGContextSetInterpolationQuality(ctx,kCGInterpolationMedium);
        CGContextDrawImage(ctx,CGRectMake(0,0,side,side),image.CGImage);
        for(NSUInteger i=0;i<side*side;i++){
            double alpha=pixels[4*i+3];if(alpha<128)continue;opaque++;
            double r=pixels[4*i]/alpha,g=pixels[4*i+1]/alpha,b=pixels[4*i+2]/alpha;
            double hi=MAX(r,MAX(g,b)),lo=MIN(r,MIN(g,b)),d=hi-lo;
            if(hi<.23||d/hi<.28)continue;
            double saturation=d/hi,h=(hi==r?(g-b)/d:hi==g?2+(b-r)/d:4+(r-g)/d)/6;
            if(h<0)h+=1;NSUInteger k=MIN(bins-1,(NSUInteger)floor(h*bins));
            double weight=saturation*saturation*(.25+hi);
            weights[k]+=weight;rr[k]+=r*weight;gg[k]+=g*weight;bb[k]+=b*weight;counts[k]++;
        }
        NSUInteger best=0;double bestWeight=0;
        for(NSUInteger k=0;k<bins;k++){
            double w=weights[(k+bins-1)%bins]+weights[k]+weights[(k+1)%bins];
            if(w>bestWeight){best=k;bestWeight=w;}
        }
        if(bestWeight>0){
            NSUInteger l=(best+bins-1)%bins,r=(best+1)%bins;
            NSUInteger n=counts[l]+counts[best]+counts[r];
            if(n>=MAX(6,(NSUInteger)ceil(opaque*.025))){
                accent=[UIColor colorWithRed:MIN(1,(rr[l]+rr[best]+rr[r])/bestWeight) green:MIN(1,(gg[l]+gg[best]+gg[r])/bestWeight) blue:MIN(1,(bb[l]+bb[best]+bb[r])/bestWeight) alpha:1];
            }
        }
        CGContextRelease(ctx);
    }
    objc_setAssociatedObject(image,&key,accent?:NSNull.null,OBJC_ASSOCIATION_RETAIN_NONATOMIC);return accent;
}
// Keep the cover hue but soften saturated artwork into the pill treatment.
// The maximum relative luminance gives the white glyph at least 3:1 contrast.
static CGFloat queueLinear(CGFloat component) {
    return component<=.04045?component/12.92:pow((component+.055)/1.055,2.4);
}
static CGFloat queueLuminance(UIColor *color) {
    CGFloat r=0,g=0,b=0,a=1;
    if (![color getRed:&r green:&g blue:&b alpha:&a]) return 0;
    return .2126*queueLinear(r)+.7152*queueLinear(g)+.0722*queueLinear(b);
}
static UIColor *queuePillColor(UIColor *source) {
    CGFloat hue=0,saturation=0,brightness=0,alpha=1;
    if (!source || ![source getHue:&hue saturation:&saturation brightness:&brightness alpha:&alpha] || saturation<.08 || alpha<.2)
        return [UIColor colorWithWhite:.44 alpha:1];
    CGFloat s=MAX(.38,MIN(.64,saturation)),v=.85;
    UIColor *pill=[UIColor colorWithHue:hue saturation:s brightness:v alpha:1];
    while (queueLuminance(pill)>.30 && v>.35) {
        v-=.025; pill=[UIColor colorWithHue:hue saturation:s brightness:v alpha:1];
    }
    return pill;
}
CGFloat SGRQueueHeadingOffset(CGFloat contentOffset,CGFloat headingStart,CGFloat headingHeight){
    if(!isfinite(contentOffset)||!isfinite(headingStart)||!isfinite(headingHeight))return 0;
    return fmax(0,fmin(fmax(0,headingHeight),contentOffset-headingStart));
}
CGFloat SGRQueueHeadingOpacity(CGFloat offset,CGFloat height){
    // Fade while rising into the fixed navigation header, not behind its buttons.
    if(!isfinite(offset)||!isfinite(height)||height<=0)return 1;
    return fmax(0,fmin(1,1-offset/fmax(1,height*.40)));
}
CGFloat SGRQueuePinnedControlsOrigin(CGFloat contentOffset,CGFloat headingStart,CGFloat trackHeadingHeight){
    if(!isfinite(contentOffset)||!isfinite(headingStart)||!isfinite(trackHeadingHeight))return 0;
    return fmax(0,fmax(0,trackHeadingHeight)-(contentOffset-headingStart));
}
NSCollectionLayoutSection *SGRQueueHeadingSpacer(CGFloat height){
    NSCollectionLayoutSize *itemSize=[NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension fractionalWidthDimension:1] heightDimension:[NSCollectionLayoutDimension absoluteDimension:1]];
    NSCollectionLayoutItem *item=[NSCollectionLayoutItem itemWithLayoutSize:itemSize];
    NSCollectionLayoutGroup *group=[NSCollectionLayoutGroup verticalGroupWithLayoutSize:itemSize subitems:@[item]];
    NSCollectionLayoutSection *section=[NSCollectionLayoutSection sectionWithGroup:group];
    NSCollectionLayoutSize *size=[NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension fractionalWidthDimension:1] heightDimension:[NSCollectionLayoutDimension absoluteDimension:fmax(1,height)]];
    NSCollectionLayoutBoundarySupplementaryItem *spacer=[NSCollectionLayoutBoundarySupplementaryItem boundarySupplementaryItemWithLayoutSize:size elementKind:UICollectionElementKindSectionHeader alignment:NSRectAlignmentTop];
    section.boundarySupplementaryItems=@[spacer];return section;
}
void SGRQueuePinContinueHeader(NSCollectionLayoutSection *section){
    for(NSCollectionLayoutBoundarySupplementaryItem *item in section.boundarySupplementaryItems)
        if([item.elementKind isEqualToString:UICollectionElementKindSectionHeader]){
            item.pinToVisibleBounds=YES;item.zIndex=10;
        }
}
// Keep the full native 44-point target and accessibility frame while shrinking
// only the visible colored capsule. The glyph and legitimate action don't move.
@interface SGRQueuePillButton : UIButton
@property(nonatomic,strong)CALayer *capsule;
@property(nonatomic,strong)UIColor *fill;
@end
@implementation SGRQueuePillButton
- (void)setBackgroundColor:(UIColor *)color{
    _fill=color;
    if(!_capsule){_capsule=[CALayer layer];_capsule.cornerCurve=kCACornerCurveContinuous;[self.layer insertSublayer:_capsule atIndex:0];}
    _capsule.backgroundColor=color.CGColor;
}
- (UIColor *)backgroundColor{return _fill;}
- (void)layoutSubviews{
    [super layoutSubviews];
    _capsule.frame=CGRectInset(self.bounds,1.5,2.5);
    _capsule.cornerRadius=_capsule.bounds.size.height/2;
}
@end

@interface SGRQueueQuickControls ()
@property(nonatomic,strong)UIScrollView *scroll;
@property(nonatomic,strong)NSArray<UIButton*> *buttons;
@property(nonatomic,strong)UIImageView *art;
@property(nonatomic,strong)UILabel *titleText,*artistText;
@property(nonatomic,strong)UILabel *sleepText;
@property(nonatomic,strong)CAShapeLayer *sleepBoundary;
@end
@implementation SGRQueueQuickControls
- (instancetype)initWithFrame:(CGRect)frame{
    if(!(self=[super initWithFrame:frame]))return nil;
    _margin=20;_accent=nil;
    _art=[UIImageView new];_art.contentMode=UIViewContentModeScaleAspectFill;_art.clipsToBounds=YES;_art.layer.cornerRadius=9;
    _titleText=[UILabel new];_titleText.font=[UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];_titleText.textColor=UIColor.whiteColor;_titleText.adjustsFontForContentSizeCategory=YES;_titleText.lineBreakMode=NSLineBreakByTruncatingTail;
    _artistText=[UILabel new];_artistText.font=[UIFont preferredFontForTextStyle:UIFontTextStyleCaption1];_artistText.textColor=[UIColor colorWithWhite:1 alpha:.63];_artistText.adjustsFontForContentSizeCategory=YES;_artistText.lineBreakMode=NSLineBreakByTruncatingTail;
    _sleepText=[UILabel new];_sleepText.textColor=UIColor.whiteColor;_sleepText.textAlignment=NSTextAlignmentCenter;
    _sleepText.font=[UIFont preferredFontForTextStyle:UIFontTextStyleCaption1];_sleepText.adjustsFontForContentSizeCategory=YES;
    _sleepText.adjustsFontSizeToFitWidth=YES;_sleepText.minimumScaleFactor=.75;_sleepText.layer.cornerCurve=kCACornerCurveContinuous;_sleepText.layer.cornerRadius=15;_sleepText.clipsToBounds=YES;_sleepText.hidden=YES;
    _sleepBoundary=[CAShapeLayer layer];_sleepBoundary.fillColor=UIColor.clearColor.CGColor;_sleepBoundary.lineDashPattern=@[@5,@4];_sleepBoundary.lineWidth=1.5;_sleepBoundary.hidden=YES;[self.layer addSublayer:_sleepBoundary];
    _scroll=[UIScrollView new];_scroll.showsHorizontalScrollIndicator=NO;_scroll.alwaysBounceHorizontal=NO;
    _scroll.contentInsetAdjustmentBehavior=UIScrollViewContentInsetAdjustmentNever;
    for(UIView *v in @[_art,_titleText,_artistText,_scroll,_sleepText])[self addSubview:v];
    NSMutableArray *buttons=[NSMutableArray array];
    __weak typeof(self) weak=self;
    for(NSInteger i=0;i<SGRQueueQuickCount;i++){
        UIButton *b=[[SGRQueuePillButton alloc]initWithFrame:CGRectZero];
        // Use explicit images/backgrounds so UIKit does not gray the active,
        // read-only AutoMix state just because it has no permitted action.
        b.imageView.contentMode=UIViewContentModeScaleAspectFit;
        [b addAction:[UIAction actionWithHandler:^(UIAction*a){[weak chooseControl:i];}] forControlEvents:UIControlEventTouchUpInside];
        b.tag=i;b.accessibilityIdentifier=[NSString stringWithFormat:@"queue.control.%ld",(long)i];[_scroll addSubview:b];[buttons addObject:b];
    }
    _buttons=buttons;[self refresh];return self;
}
- (CGFloat)heightForRoom:(CGFloat)room{
    if(self.sleepCaption.length&&room>=210)return self.hidesTrackHeading?92:140;
    return !self.hidesTrackHeading&&room>=170?98:room>=96?50:0;
}
- (UIView *)sleepDragHandle {return self.sleepText;}
- (UIColor *)sleepBoundaryColor {return queuePillColor(self.accent);}
- (void)setFutureSleep:(BOOL)futureSleep {if(_futureSleep==futureSleep)return;_futureSleep=futureSleep;[self refresh];}
- (void)setSleepCanDrag:(BOOL)sleepCanDrag {
    _sleepCanDrag=sleepCanDrag;self.sleepText.userInteractionEnabled=sleepCanDrag;
    self.sleepText.accessibilityHint=sleepCanDrag?SGL(@"Drag the line to choose when to stop"):nil;
}
- (void)setSleepCaption:(NSString *)caption {
    if(_sleepCaption==caption||[_sleepCaption isEqualToString:caption])return;
    _sleepCaption=[caption copy];self.sleepText.text=_sleepCaption;[self setNeedsLayout];
}
- (void)setHidesTrackHeading:(BOOL)hide{if(_hidesTrackHeading==hide)return;_hidesTrackHeading=hide;[self setNeedsLayout];}
- (void)setMargin:(CGFloat)margin{_margin=MAX(0,margin);[self setNeedsLayout];}
- (void)setAccent:(UIColor*)accent{if(_accent==accent||[_accent isEqual:accent])return;_accent=accent;[self refresh];}
- (void)setState:(SGRQueueQuickState)state{
    BOOL same=state.repeat==_state.repeat&&state.autoMixKnown==_state.autoMixKnown&&state.autoplayKnown==_state.autoplayKnown&&state.transportKnown==_state.transportKnown;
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
    self.sleepText.backgroundColor=[queuePillColor(self.accent) colorWithAlphaComponent:.56];
    self.sleepBoundary.strokeColor=queuePillColor(self.accent).CGColor;
    NSArray *names=@[SGL(@"Shuffle"),SGL(@"Repeat"),SGL(@"AutoMix"),SGL(@"Autoplay"),SGL(@"Sleep Timer")];
    NSArray *glyphs=@[@"shuffle",self.state.repeat==2?@"repeat.1":@"repeat",@"arrow.triangle.merge",@"infinity",@"moon.fill"];
    for(NSUInteger i=0;i<self.buttons.count;i++){
        UIButton *b=self.buttons[i];BOOL active=self.state.active[i],enabled=self.state.enabled[i];
        UIImageSymbolConfiguration *size=[UIImageSymbolConfiguration configurationWithPointSize:19 weight:UIFontWeightSemibold];
        UIImage *glyph=[UIImage systemImageNamed:glyphs[i] withConfiguration:size];
        if (!glyph && i==SGRQueueQuickAutoMix) glyph=[UIImage systemImageNamed:@"arrow.triangle.branch" withConfiguration:size] ?: [UIImage systemImageNamed:@"waveform.path" withConfiguration:size];
        UIColor *ink=[UIColor colorWithWhite:1 alpha:active||enabled?1:.52];
        UIImage *image=[glyph imageWithTintColor:ink renderingMode:UIImageRenderingModeAlwaysOriginal];
        [b setImage:image forState:UIControlStateNormal]; [b setImage:image forState:UIControlStateDisabled];
        [b setImage:image forState:UIControlStateSelected];[b setImage:image forState:UIControlStateSelected|UIControlStateDisabled];b.selected=active;
        UIColor *pill=queuePillColor(self.accent);
        b.backgroundColor=active?pill:[pill colorWithAlphaComponent:.16];
        // The AutoMix pill is explicitly a setting readout, not a way to enable streaming access.
        b.enabled=enabled;b.accessibilityLabel=names[i];
        BOOL reported=i==SGRQueueQuickAutoMix?self.state.autoMixKnown:i==SGRQueueQuickInfinity?self.state.autoplayKnown:(i==SGRQueueQuickShuffle||i==SGRQueueQuickRepeat)?self.state.transportKnown:NO;
        b.accessibilityValue=i==SGRQueueQuickNight&&self.futureSleep?SGL(@"Scheduled"):(enabled||reported)?SGL(i==SGRQueueQuickRepeat&&self.state.repeat==2?@"This Song":active?@"On":@"Off"):i==SGRQueueQuickAutoMix?SGL(@"Unknown"):SGL(@"Unavailable");
        b.accessibilityTraits=UIAccessibilityTraitButton|(active?UIAccessibilityTraitSelected:0)|(!enabled?UIAccessibilityTraitNotEnabled:0);
    }
}
- (void)layoutSubviews{
    [super layoutSubviews];CGFloat w=self.bounds.size.width,h=self.bounds.size.height,m=MIN(self.margin,w/4);
    BOOL hasHeader=!self.hidesTrackHeading&&h>=80,rtl=self.effectiveUserInterfaceLayoutDirection==UIUserInterfaceLayoutDirectionRightToLeft;
    for(UIView*v in @[_art,_titleText,_artistText])v.hidden=!hasHeader;
    CGFloat header=hasHeader?47:0,inner=MAX(0,w-2*m);
    if(hasHeader){
        _art.frame=CGRectMake(rtl?w-m-36:m,3,36,36);
        CGFloat tx=rtl?m:m+44,tw=MAX(0,inner-44);
        _titleText.frame=CGRectMake(tx,2,tw,21);_artistText.frame=CGRectMake(tx,23,tw,18);
        _titleText.textAlignment=_artistText.textAlignment=rtl?NSTextAlignmentRight:NSTextAlignmentLeft;
    }
    _scroll.frame=CGRectMake(m,header,inner,MAX(0,MIN(44,h-header)));
    CGFloat gap=8,bw=MAX(44,(inner-gap*4)/5),content=bw*5+gap*4;
    for(NSInteger i=0;i<SGRQueueQuickCount;i++){
        CGFloat x=(rtl?SGRQueueQuickCount-1-i:i)*(bw+gap);
        UIButton *button=self.buttons[i];
        CGFloat bh=MIN(44,_scroll.bounds.size.height);
        button.frame=CGRectMake(x,0,bw,bh); button.layer.cornerRadius=bh/2;
        button.layer.cornerCurve=kCACornerCurveContinuous; button.clipsToBounds=YES;
    }
    _scroll.contentSize=CGSizeMake(content,_scroll.bounds.size.height);
    BOOL boundary=self.sleepCaption.length&&h>=(self.hidesTrackHeading?85:130);
    self.sleepText.hidden=!boundary;self.sleepBoundary.hidden=!boundary;
    if(boundary){
        CGFloat pillW=MIN(inner,MAX(170,inner*.90));
        self.sleepText.frame=CGRectMake((w-pillW)/2,CGRectGetMaxY(_scroll.frame)+5,pillW,30);
        self.sleepBoundary.frame=self.bounds;
        UIBezierPath *path=[UIBezierPath bezierPath];[path moveToPoint:CGPointMake(m,h-5)];[path addLineToPoint:CGPointMake(w-m,h-5)];
        self.sleepBoundary.path=path.CGPath;
    }
}
@end
