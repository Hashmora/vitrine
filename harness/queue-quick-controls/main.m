#import <UIKit/UIKit.h>
#import "Redesigned/Player/QueueQuickControls.h"
NSString *SGL(NSString *english){return english;}
@interface AppDelegate:UIResponder<UIApplicationDelegate,UICollectionViewDataSource,UICollectionViewDelegate>
@property(nonatomic,strong)UIWindow *window;
@property(nonatomic,strong)UIViewController *host;
@property(nonatomic,strong)SGRQueueQuickControls *quick;
@property(nonatomic,strong)UICollectionView *list;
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
    self.input=(SGRQueueQuickInput){.trusted=YES,.shuffleAllowed=YES,.repeatAllowed=YES,.shuffleOn=YES,.mixKnown=YES,.mixConfigured=YES,.autoplayKnown=YES,.autoplayOn=YES,.currentTrack=YES,.validDuration=YES};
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
            [self check:buttons[0].enabled&&buttons[1].enabled&&!buttons[2].enabled&&buttons[3].enabled&&buttons[4].enabled text:@"legitimate controls and readonly AutoMix"];
            [self check:self.quick.state.active[SGRQueueQuickAutoMix]&&self.quick.state.autoMixKnown text:@"AutoMix configured readout distinct"];
            [self check:![self.quick chooseControl:SGRQueueQuickAutoMix]&&self.hits==0 text:@"AutoMix never invokes action"];
            [self.quick chooseControl:SGRQueueQuickShuffle];[self check:!self.quick.state.active[SGRQueueQuickShuffle]&&self.hits==1 text:@"shuffle callback and reported state"];
            [self.quick chooseControl:SGRQueueQuickRepeat];[self.quick chooseControl:SGRQueueQuickRepeat];
            [self check:self.quick.state.repeat==2&&self.hits==3&&[buttons[1].accessibilityValue isEqualToString:@"This Song"] text:@"repeat context/track state and accessibility"];
            [self.quick chooseControl:SGRQueueQuickNight];
            [self check:self.quick.state.active[SGRQueueQuickNight]&&self.input.ownEndOfTrack text:@"end-of-current-track timer state"];
            SGRQueueQuickInput blocked=self.input;blocked.trusted=NO;SGRQueueQuickState denied=SGRQueueQuickStateFor(blocked);
            [self check:!denied.enabled[0]&&!denied.enabled[1]&&!denied.enabled[2]&&!denied.enabled[3]&&!denied.autoMixKnown&&denied.repeat==-1 text:@"untrusted context refuses mode/autoplay and live estimate"];
            blocked=self.input;blocked.shuffleAllowed=NO;blocked.repeatAllowed=NO;blocked.autoplayKnown=NO;blocked.nativeTimer=YES;denied=SGRQueueQuickStateFor(blocked);
            [self check:!denied.enabled[0]&&!denied.enabled[1]&&!denied.enabled[3]&&!denied.enabled[4] text:@"reported restriction/missing state/native timer prevent action"];
            blocked=self.input;blocked.ownEndOfTrack=NO;blocked.ownTimer=YES;denied=SGRQueueQuickStateFor(blocked);
            [self check:!denied.enabled[4]&&denied.active[4] text:@"existing different timer not replaced"];
            [self check:SGRQueueTimeLabel(@"185000")&&[SGRQueueTimeLabel(@"185000") isEqualToString:@"3:05"]&&!SGRQueueTimeLabel(@"garbage")&&!SGRQueueTimeLabel(@"400x")&&!SGRQueueTimeLabel(@0) text:@"verified duration metadata formatting"];
            [self check:SGRQueueRowEntryDelay(0)==0&&SGRQueueRowEntryDelay(3)>.1&&SGRQueueRowEntryDelay(15)<.22 text:@"rapid stagger bounded"];
            self.quick.semanticContentAttribute=UISemanticContentAttributeForceRightToLeft;[self.quick setNeedsLayout];[self.quick layoutIfNeeded];
            [self check:buttons[0].frame.origin.x>buttons[4].frame.origin.x text:@"logical RTL order"];
            self.quick.semanticContentAttribute=UISemanticContentAttributeForceLeftToRight;[self.quick setNeedsLayout];
            SGRQueueQuickControls *small=[[SGRQueueQuickControls alloc]initWithFrame:CGRectMake(0,0,200,50)];[small layoutIfNeeded];UIScrollView *scroll=[small valueForKey:@"scroll"];
            [self check:scroll.contentSize.width>scroll.bounds.size.width&&((UIButton*)[[small valueForKey:@"buttons"] firstObject]).bounds.size.width>=44 text:@"narrow width scroll retains target width"];
            [self check:[self.quick heightForRoom:80]==0&&[self.quick heightForRoom:120]==50&&[self.quick heightForRoom:250]==98 text:@"compact vertical space guard"];
            UICollectionViewCell *cell=[UICollectionViewCell new];SGRQueueAnimateEntry(cell,2,YES);
            [self check:cell.contentView.alpha==1&&CGAffineTransformIsIdentity(cell.contentView.transform) text:@"Reduce Motion no entry transform"];
            self.rows=YES;[self.list reloadData];
        }];
        [self after:2.5 block:^{
            BOOL stable=YES;for(UICollectionViewCell*c in self.list.visibleCells)stable&=c.contentView.alpha==1&&CGAffineTransformIsIdentity(c.contentView.transform);
            [self check:stable&&self.list.visibleCells.count>0 text:@"row entry completes with untouched geometry"];
            NSUInteger pass=0;for(NSString*s in self.checks)if([s hasPrefix:@"PASS"])pass++;
            [self.checks addObject:[NSString stringWithFormat:@"%lu/%lu passed",(unsigned long)pass,(unsigned long)self.checks.count]];
            [[self.checks componentsJoinedByString:@"\n"] writeToFile:[NSTemporaryDirectory() stringByAppendingPathComponent:@"verification.txt"] atomically:YES encoding:NSUTF8StringEncoding error:nil];
        }];
    }
    return YES;
}
- (NSInteger)collectionView:(UICollectionView*)list numberOfItemsInSection:(NSInteger)section{return self.rows?12:0;}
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
