#import <UIKit/UIKit.h>
#import "Redesigned/Player/QueueQuickControls.h"
NSString *SGL(NSString *english){return english;}
@interface AppDelegate:UIResponder<UIApplicationDelegate,UICollectionViewDataSource,UICollectionViewDelegate>
@property(nonatomic,strong)UIWindow *window;
@property(nonatomic,strong)UIViewController *host;
@property(nonatomic,strong)SGRQueueQuickControls *quick;
@property(nonatomic,strong)UICollectionView *list,*scrollProbe;
@property(nonatomic,strong)NSArray<UICollectionViewCell *> *entryProbes;
@property(nonatomic,strong)UILabel *heading;
@property(nonatomic)BOOL rows;
@property(nonatomic)SGRQueueQuickInput input;
@property(nonatomic)NSInteger hits;
@property(nonatomic,strong)NSMutableArray<NSString *> *checks;
@end
@implementation AppDelegate
- (void)check:(BOOL)ok text:(NSString*)text{[self.checks addObject:[NSString stringWithFormat:@"%@ %@",ok?@"PASS":@"FAIL",text]];}
- (void)after:(double)s block:(dispatch_block_t)b{dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(s*NSEC_PER_SEC)),dispatch_get_main_queue(),b);}
- (UIImage*)art:(NSInteger)i{
    NSArray *colors=@[UIColor.systemPurpleColor,UIColor.systemBlueColor,UIColor.systemOrangeColor,UIColor.systemTealColor,UIColor.systemPinkColor];
    return [[[UIGraphicsImageRenderer alloc]initWithSize:CGSizeMake(60,60)] imageWithActions:^(UIGraphicsImageRendererContext *ctx){
        [colors[i%colors.count] setFill];UIRectFill(CGRectMake(0,0,60,60));[[UIColor colorWithWhite:1 alpha:.22] setFill];[[UIBezierPath bezierPathWithOvalInRect:CGRectMake(8,9,47,47)] fill];}];
}
- (void)update{self.quick.state=SGRQueueQuickStateFor(self.input);}
- (BOOL)application:(UIApplication*)app didFinishLaunchingWithOptions:(NSDictionary*)options{
    self.checks=[NSMutableArray new];
    self.window=[[UIWindow alloc]initWithFrame:UIScreen.mainScreen.bounds];
    self.host=[UIViewController new];self.host.view.backgroundColor=[UIColor colorWithWhite:.075 alpha:1];
    self.window.rootViewController=self.host;[self.window makeKeyAndVisible];
    CGFloat w=self.host.view.bounds.size.width;
    self.quick=[[SGRQueueQuickControls alloc]initWithFrame:CGRectMake(0,85,w,98)];
    self.quick.autoresizingMask=UIViewAutoresizingFlexibleWidth;
    [self.quick setTrackTitle:@"Open Sky" artist:@"Original example" image:[self art:0]];
    self.input=(SGRQueueQuickInput){.trusted=YES,.shuffleAllowed=YES,.repeatAllowed=YES,.shuffleOn=YES,.mixKnown=YES,.mixConfigured=YES,.autoplayKnown=YES,.autoplayOn=YES,.autoplayActionAllowed=YES,.currentTrack=YES,.validDuration=YES};
    [self update];
    __weak typeof(self) weak=self;
    self.quick.chosen=^(SGRQueueQuickControl control){
        AppDelegate*d=weak;if(!d)return;d.hits++;
        SGRQueueQuickInput in=d.input;
        if(control==SGRQueueQuickShuffle)in.shuffleOn=!in.shuffleOn;
        else if(control==SGRQueueQuickRepeat){NSInteger r=in.repeatTrack?2:in.repeatContext?1:0;NSInteger n=(r+1)%3;in.repeatTrack=n==2;in.repeatContext=n!=0;}
        else if(control==SGRQueueQuickInfinity)in.autoplayOn=!in.autoplayOn;
        else if(control==SGRQueueQuickNight){in.ownTimer=!in.ownTimer;in.ownEndOfTrack=in.ownTimer;}
        d.input=in;[d update];
    };
    [self.host.view addSubview:self.quick];
    self.heading=[[UILabel alloc]initWithFrame:CGRectMake(16,190,w-32,32)];self.heading.font=[UIFont systemFontOfSize:22 weight:UIFontWeightSemibold];self.heading.text=@"Continue playing";self.heading.textColor=UIColor.whiteColor;[self.host.view addSubview:self.heading];
    UICollectionLayoutListConfiguration *config=[[UICollectionLayoutListConfiguration alloc]initWithAppearance:UICollectionLayoutListAppearancePlain];config.showsSeparators=NO;config.backgroundColor=UIColor.clearColor;
    self.list=[[UICollectionView alloc]initWithFrame:CGRectMake(0,222,w,self.host.view.bounds.size.height-252) collectionViewLayout:[UICollectionViewCompositionalLayout layoutWithListConfiguration:config]];
    self.list.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;self.list.backgroundColor=UIColor.clearColor;self.list.dataSource=self;self.list.delegate=self;
    [self.list registerClass:UICollectionViewListCell.class forCellWithReuseIdentifier:@"row"];[self.host.view addSubview:self.list];
    if([NSProcessInfo.processInfo.arguments containsObject:@"demo"]){
        [self after:1.9 block:^{self.rows=YES;[self.list reloadData];}];
        [self after:4 block:^{[self.quick chooseControl:SGRQueueQuickRepeat];}];
        [self after:6 block:^{[self.quick chooseControl:SGRQueueQuickNight];}];
        [self after:8 block:^{[self.quick chooseControl:SGRQueueQuickInfinity];}];
    }else{
        [self after:1 block:^{
            NSArray<UIButton*> *buttons=[self.quick valueForKey:@"buttons"];
            [self.quick layoutIfNeeded];[self check:buttons.count==5 text:@"five native pill buttons"];
            CGFloat width=buttons[0].bounds.size.width;
            BOOL equal=YES;for(UIButton*b in buttons)equal&=fabs(b.bounds.size.width-width)<.1&&b.bounds.size.height>=44;
            [self check:equal&&width>=44 text:@"equally spaced touch targets"];
            CALayer *capsule=[buttons[0] valueForKey:@"capsule"];
            [self check:capsule&&fabs(capsule.bounds.size.height-39)<.1&&fabs(capsule.bounds.size.width-(width-3))<.1 text:@"visible capsules smaller with unchanged accessible 44-point target"];
            [self check:SGRQueueHeadingOffset(150,100,100)==50&&SGRQueueHeadingOffset(350,100,100)==100&&SGRQueueHeadingOffset(40,100,100)==0 text:@"heading displacement clamps to real measured spacer"];
            [self check:SGRQueueHeadingOpacity(0,100)==1&&SGRQueueHeadingOpacity(25,100)>0&&SGRQueueHeadingOpacity(75,100)==0 text:@"heading fades before colliding with fixed navigation"];
            [self check:SGRQueuePinnedControlsOrigin(100,100,90)==90&&SGRQueuePinnedControlsOrigin(124,100,90)==66&&SGRQueuePinnedControlsOrigin(190,100,90)==0&&SGRQueuePinnedControlsOrigin(870,100,90)==0 text:@"five actions move with cover then remain fixed during deep scroll"];
            [self check:SGRQueuePinnedControlsOrigin(70,100,90)==120&&SGRQueuePinnedControlsOrigin(100,100,90)==90 text:@"reverse scroll restores the natural cover and controls geometry"];
            [self check:buttons[0].enabled&&buttons[1].enabled&&!buttons[2].enabled&&buttons[3].enabled&&buttons[4].enabled text:@"legitimate controls and readonly AutoMix"];
            self.quick.accent=[UIColor colorWithRed:.72 green:.18 blue:.23 alpha:1];
            CGFloat ar=0,ag=0,ab=0,aa=0,ir=0,ig=0,ib=0,ia=0;
            UIColor *red=buttons[0].backgroundColor;
            [red getRed:&ar green:&ag blue:&ab alpha:&aa];
            [buttons[1].backgroundColor getRed:&ir green:&ig blue:&ib alpha:&ia];
            [self check:ar>ag&&ar>ab&&aa==1&&fabs(ar-ir)<.01&&fabs(ag-ig)<.01&&fabs(ab-ib)<.01&&ia<.30 text:@"red cover gives coral active pills and subtler same-hue inactive fill"];
            UIGraphicsImageRenderer *artRender=[[UIGraphicsImageRenderer alloc]initWithSize:CGSizeMake(96,96)];
            UIImage *whiteRed=[artRender imageWithActions:^(UIGraphicsImageRendererContext *ctx){[UIColor.whiteColor setFill];UIRectFill(CGRectMake(0,0,96,96));[UIColor.redColor setFill];UIRectFill(CGRectMake(36,15,24,66));}];
            UIColor *accent=SGRQueueArtworkAccent(whiteRed);CGFloat r=0,g=0,b=0,a=1;[accent getRed:&r green:&g blue:&b alpha:&a];
            [self check:accent&&r>g*1.6&&r>b*1.6 text:@"small red accent on pale artwork stays red, not gray"];
            UIImage *white=[artRender imageWithActions:^(UIGraphicsImageRendererContext *ctx){[UIColor.whiteColor setFill];UIRectFill(CGRectMake(0,0,96,96));}];
            [self check:SGRQueueArtworkAccent(white)==nil text:@"monochrome cover has neutral fallback"];

            [self check:[buttons[2].backgroundColor isEqual:red]&&!buttons[2].enabled&&[buttons[2] imageForState:UIControlStateDisabled].renderingMode==UIImageRenderingModeAlwaysOriginal text:@"configured readonly AutoMix retains active fill and original white glyph"];
            self.quick.accent=[UIColor colorWithRed:.12 green:.25 blue:.8 alpha:1];
            [buttons[0].backgroundColor getRed:&ar green:&ag blue:&ab alpha:&aa];
            [self check:ab>ar&&ab>ag&&![buttons[0].backgroundColor isEqual:red] text:@"cover change recolors pills without changing playback state"];
            self.quick.accent=nil;
            [buttons[0].backgroundColor getRed:&ar green:&ag blue:&ab alpha:&aa];
            [self check:fabs(ar-ag)<.01&&fabs(ag-ab)<.01 text:@"missing artwork uses neutral fallback instead of unrelated accent"];
            [self check:self.quick.state.active[SGRQueueQuickAutoMix]&&self.quick.state.autoMixKnown text:@"AutoMix configured readout distinct"];
            [self check:![self.quick chooseControl:SGRQueueQuickAutoMix]&&self.hits==0 text:@"AutoMix never invokes action"];
            [self.quick chooseControl:SGRQueueQuickShuffle];[self check:!self.quick.state.active[SGRQueueQuickShuffle]&&self.hits==1 text:@"shuffle callback and reported state"];
            [self.quick chooseControl:SGRQueueQuickRepeat];[self.quick chooseControl:SGRQueueQuickRepeat];
            [self check:self.quick.state.repeat==2&&self.hits==3&&[buttons[1].accessibilityValue isEqualToString:@"This Song"] text:@"repeat context/track state and accessibility"];
            [self check:[self.quick chooseControl:SGRQueueQuickInfinity]&&!self.quick.state.active[SGRQueueQuickInfinity]&&!buttons[3].selected text:@"infinity toggles real reported Autoplay off in the authorized fixture"];
            [self check:[self.quick chooseControl:SGRQueueQuickInfinity]&&self.quick.state.active[SGRQueueQuickInfinity]&&buttons[3].selected text:@"infinity toggles real reported Autoplay on in the authorized fixture"];

            [self.quick chooseControl:SGRQueueQuickNight];
            [self check:self.quick.state.active[SGRQueueQuickNight]&&self.input.ownEndOfTrack text:@"end-of-current-track timer state"];
            SGRQueueQuickInput blocked=self.input;blocked.trusted=NO;blocked.autoplayActionAllowed=NO;
            SGRQueueQuickState denied=SGRQueueQuickStateFor(blocked);
            [self check:!denied.enabled[0]&&!denied.enabled[1]&&!denied.enabled[2]&&!denied.enabled[3]&&!denied.autoMixKnown&&denied.repeat==-1 text:@"untrusted transport and independently denied account refuse actions"];
            blocked.transportReported=YES;denied=SGRQueueQuickStateFor(blocked);
            [self check:!denied.enabled[0]&&!denied.enabled[1]&&!denied.enabled[2]&&!denied.enabled[3]&&denied.autoMixKnown&&denied.autoplayKnown&&denied.repeat>=0 text:@"reported readouts remain visible without granting any action"];
            [self check:SGRQueueAutoplayAllowed(YES,YES,YES)&&!SGRQueueAutoplayAllowed(NO,YES,YES)&&!SGRQueueAutoplayAllowed(YES,NO,YES)&&!SGRQueueAutoplayAllowed(YES,YES,NO) text:@"native account setter and music availability required; absent setter episode unknown denied"];
            [self check:SGRQueueAutoplaySectionVisible(YES,NO)&&SGRQueueAutoplaySectionVisible(NO,YES)&&!SGRQueueAutoplaySectionVisible(NO,NO) text:@"native lower Autoplay switch remains present with no recommendation rows"];
            SGRQueueQuickInput account=self.input;account.trusted=NO;account.transportReported=NO;
            account.autoplayActionAllowed=SGRQueueAutoplayAllowed(YES,YES,YES);account.autoplayOn=NO;
            self.quick.state=SGRQueueQuickStateFor(account);
            [self check:self.quick.state.autoplayKnown&&buttons[3].enabled&&!buttons[3].selected&&!buttons[0].enabled&&!buttons[1].enabled&&!buttons[2].enabled text:@"genuine Autoplay account control remains usable without unrelated transport capability"];
            account.autoplayOn=YES;self.quick.state=SGRQueueQuickStateFor(account);
            [self check:buttons[3].selected&&buttons[3].enabled text:@"independently reported account observer updates upper Infinity"];
            account.autoplayActionAllowed=NO;self.quick.state=SGRQueueQuickStateFor(account);
            NSInteger untouched=self.hits;
            [self check:![self.quick chooseControl:SGRQueueQuickInfinity]&&self.hits==untouched&&buttons[3].selected text:@"availability lost: readout remains, stale action refused"];
            account.autoplayKnown=NO;account.autoplayActionAllowed=YES;self.quick.state=SGRQueueQuickStateFor(account);
            [self check:!buttons[3].enabled&&!buttons[3].selected&&!self.quick.state.autoplayKnown text:@"unavailable account cannot be enabled by action flag alone"];
            [self update];
            SGRQueueQuickState forecast=SGRQueueQuickStateFor(self.input);
            forecast.transportKnown=YES;forecast.autoplayKnown=YES;forecast.active[SGRQueueQuickInfinity]=YES;
            forecast.repeat=1;
            [self check:[SGRQueueForecastTitle(forecast,NO,NO,NO,YES,@"12:00") isEqual:@"Repeat on"] text:@"native repeat context precedes autoplay and misleading end clock"];
            forecast.repeat=2;
            [self check:[SGRQueueForecastTitle(forecast,NO,NO,NO,YES,@"12:00") isEqual:@"Repeat one on"] text:@"native repeat track precedes context and recommendation forecast"];
            [self check:[SGRQueueForecastTitle(forecast,YES,YES,NO,YES,nil) isEqual:@"Scheduled end-of-track timer"]&&[SGRQueueForecastTitle(forecast,NO,YES,NO,YES,nil) isEqual:@"End-of-track timer"] text:@"real stop plans precede repeat forecast"];
            forecast.repeat=0;
            [self check:[SGRQueueForecastTitle(forecast,NO,NO,NO,YES,@"12:00") isEqual:@"Then Autoplay keeps it going"] text:@"Autoplay describes recommendations when no repeat reported"];
            [self check:[SGRQueueForecastTitle(forecast,NO,NO,NO,NO,@"12:00") isEqual:@"Autoplay · On"] text:@"no invented next recommendation while the native queue has not reported one"];
            [self check:[SGRQueueForecastTitle(forecast,NO,NO,YES,YES,@"12:00") isEqual:@"Autoplay was not saved"] text:@"native backend rejection cannot promise recommendations"];
            forecast.active[SGRQueueQuickInfinity]=NO;
            [self check:[SGRQueueForecastTitle(forecast,NO,NO,NO,YES,@"12:00") isEqual:@"Queue ends at 12:00"] text:@"known finite end remains when both native repeat and Autoplay off"];
            self.quick.hidesTrackHeading=YES;[self check:[self.quick heightForRoom:250]==50 text:@"inline player avoids duplicate track header"];self.quick.hidesTrackHeading=NO;

            blocked=self.input;blocked.shuffleAllowed=NO;blocked.repeatAllowed=NO;blocked.autoplayKnown=NO;blocked.nativeTimer=YES;denied=SGRQueueQuickStateFor(blocked);
            [self check:!denied.enabled[0]&&!denied.enabled[1]&&!denied.enabled[3]&&!denied.enabled[4] text:@"reported restriction/missing state/native timer prevent action"];
            blocked=self.input;blocked.ownEndOfTrack=NO;blocked.ownTimer=YES;denied=SGRQueueQuickStateFor(blocked);
            [self check:!denied.enabled[4]&&denied.active[4] text:@"existing different timer not replaced"];
            [self check:SGRQueueTimeLabel(@"185000")&&[SGRQueueTimeLabel(@"185000") isEqualToString:@"3:05"]&&!SGRQueueTimeLabel(@"garbage")&&!SGRQueueTimeLabel(@"400x")&&!SGRQueueTimeLabel(@0) text:@"verified duration metadata formatting"];
            NSDate *anchor=[NSDate dateWithTimeIntervalSince1970:1700000000];
            NSArray *durations=@[@"60000",@120000,@"30000"];
            NSArray *ends=SGRQueueProjectedEnds(durations,30,anchor,YES);
            [self check:SGRQueueRemainingSeconds(durations)==210&&[ends[0] timeIntervalSinceDate:anchor]==90&&[ends[2] timeIntervalSinceDate:anchor]==240 text:@"finite durations and projected finish include current remaining time"];
            ends=SGRQueueProjectedEnds(@[@"60000",NSNull.null,@120000],30,anchor,YES);
            [self check:SGRQueueRemainingSeconds(@[@"60000",NSNull.null,@120000])<0&&[ends[0] isKindOfClass:NSDate.class]&&ends[1]==NSNull.null&&ends[2]==NSNull.null text:@"unknown duration invalidates subsequent forecasts rather than guessing"];
            ends=SGRQueueProjectedEnds(durations,30,anchor,NO);
            [self check:ends.count==3&&ends[0]==NSNull.null&&ends[2]==NSNull.null text:@"paused or repeating transport can withhold all wall-clock estimates"];
            [self check:SGRQueueProjectedEnds(durations,-1,anchor,YES)[0]==NSNull.null&&SGRQueueRemainingSeconds(@[])==0 text:@"invalid current remainder unavailable; verified empty finite queue totals zero"];
            self.quick.sleepCaption=@"End of current track";
            [self check:[self.quick heightForRoom:250]==140&&[self.quick heightForRoom:120]==50 text:@"verified current timer adds a boundary only with enough room"];
            self.quick.sleepCaption=nil;
            NSArray *order=@[@"uid-a:track-a",@"uid-b:track-b",@"uid-c:track-c"];
            NSArray *tail=@[@"uid-b:track-b",@"uid-c:track-c"];
            SGRQueueSleepPlan *plan=[[SGRQueueSleepPlan alloc]initWithSequence:order context:@"context" target:order[1] position:9 duration:10 tick:20];
            [self check:plan&&[plan observeSequence:order context:@"context" position:9.5 duration:10 tick:20.5 eligible:YES]==SGRQueueSleepWaiting text:@"future plan waits and observes continuous progress"];
            [self check:[plan observeSequence:order context:@"context" position:10 duration:10 tick:21 eligible:YES]==SGRQueueSleepWaiting&&[plan observeSequence:tail context:@"context" position:0 duration:25 tick:21.1 eligible:YES]==SGRQueueSleepReady text:@"only a contiguous exact target after observed EOF may hand off"];
            plan=[[SGRQueueSleepPlan alloc]initWithSequence:order context:@"context" target:order[1] position:3 duration:10 tick:20];
            [self check:[plan observeSequence:tail context:@"context" position:0 duration:25 tick:20.1 eligible:YES]==SGRQueueSleepCancelled text:@"skip without observed completion cancels, never targets next"];
            plan=[[SGRQueueSleepPlan alloc]initWithSequence:order context:@"context" target:order[2] position:9 duration:10 tick:20];
            [self check:[plan observeSequence:@[order[0],order[2],order[1]] context:@"context" position:9.2 duration:10 tick:20.2 eligible:YES]==SGRQueueSleepCancelled text:@"reorder cancels immutable queue plan"];
            [self check:![[SGRQueueSleepPlan alloc]initWithSequence:@[order[0],order[1],order[1]] context:@"context" target:order[1] position:0 duration:10 tick:20] text:@"ambiguous duplicate occurrence cannot be armed"];
            plan=[[SGRQueueSleepPlan alloc]initWithSequence:order context:@"context" target:order[1] position:2 duration:10 tick:20];
            [self check:[plan observeSequence:order context:@"different" position:2.1 duration:10 tick:20.1 eligible:YES]==SGRQueueSleepCancelled text:@"context change cancels future stop"];
            plan=[[SGRQueueSleepPlan alloc]initWithSequence:order context:@"context" target:order[1] position:2 duration:10 tick:20];
            [self check:[plan observeSequence:order context:@"context" position:9.9 duration:10 tick:20.1 eligible:YES]==SGRQueueSleepCancelled text:@"seek near end cannot be mistaken for natural progress"];
            plan=[[SGRQueueSleepPlan alloc]initWithSequence:order context:@"context" target:order[1] position:2 duration:10 tick:20];
            [self check:[plan observeSequence:order context:@"context" position:2.1 duration:10 tick:20.1 eligible:NO]==SGRQueueSleepCancelled text:@"lost eligibility or view closure cancels"];
            [self check:SGRQueueRowEntryDelay(0)==0&&SGRQueueRowEntryDelay(3)>.12&&SGRQueueRowEntryDelay(15)<.31 text:@"rapid stagger bounded"];
            self.quick.semanticContentAttribute=UISemanticContentAttributeForceRightToLeft;[self.quick setNeedsLayout];[self.quick layoutIfNeeded];
            [self check:buttons[0].frame.origin.x>buttons[4].frame.origin.x text:@"logical RTL order"];
            self.quick.semanticContentAttribute=UISemanticContentAttributeForceLeftToRight;[self.quick setNeedsLayout];
            SGRQueueQuickControls *small=[[SGRQueueQuickControls alloc]initWithFrame:CGRectMake(0,0,200,50)];[small layoutIfNeeded];UIScrollView *scroll=[small valueForKey:@"scroll"];
            [self check:scroll.contentSize.width>scroll.bounds.size.width&&((UIButton*)[[small valueForKey:@"buttons"] firstObject]).bounds.size.width>=44 text:@"narrow width scroll retains target width"];
            [self check:[self.quick heightForRoom:80]==0&&[self.quick heightForRoom:120]==50&&[self.quick heightForRoom:250]==98 text:@"compact vertical space guard"];
            UICollectionViewCell *cell=[UICollectionViewCell new];SGRQueueAnimateEntry(cell,2,YES);
            [self check:cell.alpha==1&&CGAffineTransformIsIdentity(cell.transform) text:@"Reduce Motion no entry transform"];
            self.rows=YES;[self.list reloadData];
            NSMutableArray *entry=[NSMutableArray array];
            for(NSUInteger i=0;i<5;i++){
                UICollectionViewCell *probe=[[UICollectionViewCell alloc]initWithFrame:CGRectMake(0,40+i*12,32,12)];
                probe.backgroundColor=UIColor.whiteColor;[self.host.view addSubview:probe];[entry addObject:probe];
                SGRQueuePrepareEntry(probe);SGRQueueAnimateEntry(probe,i,NO);
            }
            self.entryProbes=entry;
        }];
        [self after:1.10 block:^{
            CALayer *first=(CALayer *)self.entryProbes.firstObject.layer.presentationLayer;
            CALayer *last=(CALayer *)self.entryProbes.lastObject.layer.presentationLayer;
            [self check:first&&last&&first.opacity>last.opacity+.1&&last.opacity<.1 text:@"rendered first row enters visibly before later row"];
        }];
        [self after:1.6 block:^{
            BOOL complete=YES;for(UICollectionViewCell *probe in self.entryProbes){CALayer *shown=(CALayer *)probe.layer.presentationLayer;complete&=(!shown||shown.opacity>.98);[probe removeFromSuperview];}
            [self check:complete text:@"staggered row presentation returns to full visibility"];
            self.entryProbes=nil;
        }];
        [self after:2.5 block:^{
            BOOL stable=YES;for(UICollectionViewCell*c in self.list.visibleCells)stable&=c.alpha==1&&CGAffineTransformIsIdentity(c.transform);
            [self check:stable&&self.list.visibleCells.count>0 text:@"row entry completes with untouched geometry"];
            // Exercise the same native spacer and sticky supplementary helper
            // against a real compositional layout with an empty leading section.
            UICollectionViewCompositionalLayout *probeLayout=[[UICollectionViewCompositionalLayout alloc]initWithSectionProvider:^NSCollectionLayoutSection *(NSInteger index,id<NSCollectionLayoutEnvironment> env){
                if(index==0)return SGRQueueHeadingSpacer(140);
                UICollectionLayoutListConfiguration *config=[[UICollectionLayoutListConfiguration alloc]initWithAppearance:UICollectionLayoutListAppearancePlain];
                config.headerMode=UICollectionLayoutListHeaderModeSupplementary;config.headerTopPadding=0;config.showsSeparators=NO;
                NSCollectionLayoutSection *section=[NSCollectionLayoutSection sectionWithListConfiguration:config layoutEnvironment:env];
                if(index==1)SGRQueuePinContinueHeader(section);return section;
            }];
            self.scrollProbe=[[UICollectionView alloc]initWithFrame:CGRectMake(0,95,self.host.view.bounds.size.width,390) collectionViewLayout:probeLayout];
            self.scrollProbe.backgroundColor=UIColor.blackColor;self.scrollProbe.contentInsetAdjustmentBehavior=UIScrollViewContentInsetAdjustmentNever;self.scrollProbe.contentInset=UIEdgeInsetsMake(50,0,0,0);
            [self.scrollProbe registerClass:UICollectionViewListCell.class forCellWithReuseIdentifier:@"row"];
            [self.scrollProbe registerClass:UICollectionReusableView.class forSupplementaryViewOfKind:UICollectionElementKindSectionHeader withReuseIdentifier:@"testHead"];
            self.scrollProbe.dataSource=self;[self.host.view addSubview:self.scrollProbe];[self.scrollProbe reloadData];self.scrollProbe.contentOffset=CGPointZero;[self.scrollProbe layoutIfNeeded];
        }];
        [self after:3.1 block:^{
            UICollectionView *probe=self.scrollProbe;[probe layoutIfNeeded];
            UICollectionViewLayoutAttributes *spacer=[probe layoutAttributesForSupplementaryElementOfKind:UICollectionElementKindSectionHeader atIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
            NSIndexPath *heading=[NSIndexPath indexPathForItem:0 inSection:1];
            UICollectionViewLayoutAttributes *natural=[probe layoutAttributesForSupplementaryElementOfKind:UICollectionElementKindSectionHeader atIndexPath:heading];
            [self check:spacer&&fabs(spacer.frame.size.height-140)<1&&natural&&CGRectGetMinY(natural.frame)>=139 text:@"actual empty leading spacer reserves cover and pills and no fake row"];
            probe.contentOffset=CGPointMake(0,245);[probe layoutIfNeeded];
            UICollectionReusableView *visible=[probe supplementaryViewForElementKind:UICollectionElementKindSectionHeader atIndexPath:heading];
            CGRect pinned=visible?[visible convertRect:visible.bounds toView:self.host.view]:CGRectNull;
            [self check:visible&&!CGRectIsNull(pinned)&&fabs(CGRectGetMinY(pinned)-CGRectGetMinY(probe.frame)-50)<2 text:@"actual Continue playing header pins below the fixed 50-point action row"];
            // An armed current-track sleep boundary expands the SAME action
            // area: the native pinned heading follows the changed inset.
            probe.contentInset=UIEdgeInsetsMake(92,0,0,0);probe.contentOffset=CGPointMake(0,280);[probe layoutIfNeeded];
            visible=[probe supplementaryViewForElementKind:UICollectionElementKindSectionHeader atIndexPath:heading];
            pinned=visible?[visible convertRect:visible.bounds toView:self.host.view]:CGRectNull;
            [self check:visible&&!CGRectIsNull(pinned)&&fabs(CGRectGetMinY(pinned)-CGRectGetMinY(probe.frame)-92)<2 text:@"expanded current-track sleep controls retain a separate pinned header below"];
            probe.contentInset=UIEdgeInsetsMake(50,0,0,0);
            probe.contentOffset=CGPointMake(0,probe.contentSize.height-probe.bounds.size.height);[probe layoutIfNeeded];
            visible=[probe supplementaryViewForElementKind:UICollectionElementKindSectionHeader atIndexPath:heading];
            CGRect final=visible?[visible convertRect:visible.bounds toView:self.host.view]:CGRectNull;
            [self check:!visible||CGRectGetMaxY(final)<=CGRectGetMinY(probe.frame)+2 text:@"Continue playing releases after the next section"];
            probe.contentOffset=CGPointMake(0,0);[probe layoutIfNeeded];
            natural=[probe layoutAttributesForSupplementaryElementOfKind:UICollectionElementKindSectionHeader atIndexPath:heading];
            [self check:natural&&CGRectGetMinY(natural.frame)>=139 text:@"returning to beginning restores cover spacer and real heading"];
            [probe removeFromSuperview];self.scrollProbe=nil;
            NSUInteger pass=0;for(NSString*s in self.checks)if([s hasPrefix:@"PASS"])pass++;
            [self.checks addObject:[NSString stringWithFormat:@"%lu/%lu passed",(unsigned long)pass,(unsigned long)self.checks.count]];
            [[self.checks componentsJoinedByString:@"\n"] writeToFile:[NSTemporaryDirectory() stringByAppendingPathComponent:@"verification.txt"] atomically:YES encoding:NSUTF8StringEncoding error:nil];
        }];
    }
    return YES;
}
- (NSInteger)numberOfSectionsInCollectionView:(UICollectionView *)list{return list==self.scrollProbe?3:1;}
- (NSInteger)collectionView:(UICollectionView*)list numberOfItemsInSection:(NSInteger)section{return list==self.scrollProbe?(section==0?0:12):(self.rows?12:0);}
- (UICollectionReusableView *)collectionView:(UICollectionView*)list viewForSupplementaryElementOfKind:(NSString*)kind atIndexPath:(NSIndexPath*)path{
    UICollectionReusableView *view=[list dequeueReusableSupplementaryViewOfKind:kind withReuseIdentifier:@"testHead" forIndexPath:path];
    view.backgroundColor=path.section==0?UIColor.clearColor:UIColor.darkGrayColor;return view;
}
- (UICollectionViewCell*)collectionView:(UICollectionView*)list cellForItemAtIndexPath:(NSIndexPath*)path{
    UICollectionViewListCell*cell=[list dequeueReusableCellWithReuseIdentifier:@"row" forIndexPath:path];
    NSArray *titles=@[@"Morning Current",@"Soft Horizon",@"Quiet Circuit",@"Blue Window",@"Afterglow",@"Night Signal"];
    UIListContentConfiguration *c=UIListContentConfiguration.subtitleCellConfiguration;c.text=titles[path.item%titles.count];c.secondaryText=@"Original sample";c.image=[self art:path.item+1];c.imageProperties.maximumSize=CGSizeMake(46,46);c.imageProperties.cornerRadius=9;c.textProperties.color=UIColor.whiteColor;c.secondaryTextProperties.color=UIColor.lightGrayColor;
    cell.contentConfiguration=c;cell.backgroundConfiguration=UIBackgroundConfiguration.clearConfiguration;
    UILabel *label=[UILabel new];label.font=[UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightRegular];label.textColor=UIColor.secondaryLabelColor;label.text=SGRQueueTimeLabel(@(185000+path.item*2000));[label sizeToFit];
    UICellAccessoryCustomView*duration=[[UICellAccessoryCustomView alloc]initWithCustomView:label placement:UICellAccessoryPlacementTrailing];duration.maintainsFixedSize=YES;duration.reservedLayoutWidth=label.bounds.size.width+8;
    UICellAccessoryReorder *handle=[UICellAccessoryReorder new];handle.displayedState=UICellAccessoryDisplayedAlways;handle.showsVerticalSeparator=NO;handle.tintColor=UIColor.tertiaryLabelColor;
    cell.accessories=@[duration,handle];return cell;
}
- (void)collectionView:(UICollectionView*)list willDisplayCell:(UICollectionViewCell*)cell forItemAtIndexPath:(NSIndexPath*)path{
    SGRQueueAnimateEntry(cell,path.item,UIAccessibilityIsReduceMotionEnabled());
}
@end
int main(int argc,char**argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(AppDelegate.class));}}
