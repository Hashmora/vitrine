#import <UIKit/UIKit.h>
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Redesigned/Navbar/NavbarPreview.h"
#import "Redesigned/Navbar/NavbarPreviewState.h"
#import "Redesigned/Navbar/TabBarColor.h"
#import "Redesigned/Kit/SGRAccentSwatches.h"
#import "Redesigned/Navbar/Navbar.h"
#import "Redesigned/NowPlayingBar/NowPlayingBar.h"
#import "Native/NowPlayingBar/NowPlayingBar.h"

@interface TabFixture : UIView
@end
@implementation TabFixture
- (CGSize)sizeThatFits:(CGSize)size { return CGSizeMake(size.width, 62); }
@end

static UIView *find(UIView *root, Class cls) {
    if ([root isKindOfClass:cls]) return root;
    for (UIView *child in root.subviews) { UIView *match = find(child, cls); if (match) return match; }
    return nil;
}
static NSArray *visibleSubviews(UIView *view) {
    NSMutableArray *result = [NSMutableArray array];
    for (UIView *child in view.subviews) if (!child.hidden) [result addObject:child];
    return result;
}

@interface Demo : UIViewController
@property (nonatomic, strong) SGRNavbarPreview *preview;
@property (nonatomic, strong) TabFixture *tab;
@property (nonatomic, strong) NSMutableArray<NSString *> *results;
@property (nonatomic) NSUInteger failures;
@property (nonatomic, strong) NSArray<NSString *> *demoKeys;
@property (nonatomic, strong) UIStackView *controls;
@end
@implementation Demo
- (void)check:(BOOL)ok text:(NSString *)message {
    if (!ok) self.failures++;
    [self.results addObject:[NSString stringWithFormat:@"%@ %@", ok ? @"PASS" : @"FAIL", message]];
}
- (void)refresh {
    [self.preview setMinimizeAvailable:SGEnabled(SGRKeyNavbarMinimize)];
    [self.preview showState:SGRMiniPlayerPreviewState(self.preview.minimized, self.view.window)
                    leading:[UIImage systemImageNamed:@"house.fill"] trailing:SGHidden(SGRKeyNavbarAutoSplit) ? [UIImage systemImageNamed:@"magnifyingglass"] : nil
                      color:SGRMiniPlayerColor() tabColor:SGRTabBarColor() ink:SGRTabBarInk() compactTabs:SGHidden(SGRKeyNavbarCompact)];
    [self.preview setNeedsLayout]; [self.preview layoutIfNeeded];
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Tab bar & mini player";
    self.view.backgroundColor = UIColor.blackColor;
    self.results = [NSMutableArray array];
    self.tab = [TabFixture new];
    UITabBar *bar = [UITabBar new];
    bar.items = @[[[UITabBarItem alloc] initWithTitle:@"Home" image:[UIImage systemImageNamed:@"house"] tag:0],
                  [[UITabBarItem alloc] initWithTitle:@"Search" image:[UIImage systemImageNamed:@"magnifyingglass"] tag:1],
                  [[UITabBarItem alloc] initWithTitle:@"Library" image:[UIImage systemImageNamed:@"books.vertical"] tag:2]];
    bar.selectedItem = bar.items.firstObject;
    bar.frame = CGRectMake(0,0,350,62); bar.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [self.tab addSubview:bar];
    self.preview = [[SGRNavbarPreview alloc] initWithTabBar:self.tab];
    __weak Demo *weak = self;
    self.preview.modeChanged = ^{ [weak refresh]; };
    [self.view addSubview:self.preview];
    // Ordinary settings controls for the demo, not actual Spotify playback.
    UIButton *native = [UIButton buttonWithType:UIButtonTypeSystem];
    [native setTitle:@"Native mini player settings" forState:UIControlStateNormal];
    [native addTarget:self action:@selector(openNative) forControlEvents:UIControlEventTouchUpInside];
    self.demoKeys = @[SGRKeyNavbarMinimize,SGRKeyNavbarAutoSplit,SGRKeyBarProgress,SGRKeyBarCompact,SGRKeyBarNextButton,SGRKeyBarArtworkShape,SGRHideBarConnect,SGRKeyBarInlineConnect];
    NSArray *titles = @[@"Minimize on scroll",@"Split Search when minimized",@"Progress bar",@"Compact mini player",@"Next button",@"Circle artwork",@"Hide device button",@"Device button when minimized"];
    self.controls = [UIStackView new]; self.controls.axis=UILayoutConstraintAxisVertical; self.controls.spacing=5;
    for(NSUInteger i=0;i<titles.count;i++) {
        UILabel *title=[UILabel new]; title.text=titles[i]; title.font=[UIFont systemFontOfSize:15]; title.textColor=UIColor.whiteColor;
        UISwitch *toggle=[UISwitch new]; toggle.tag=i; toggle.on= i==0 || i==1 || i==2 || i==3 || i==4;
        [toggle addTarget:self action:@selector(demoToggled:) forControlEvents:UIControlEventValueChanged];
        UIStackView *row=[[UIStackView alloc] initWithArrangedSubviews:@[title,toggle]];
        row.alignment=UIStackViewAlignmentCenter; [self.controls addArrangedSubview:row];
    }
    [self.controls addArrangedSubview:native];
    [self.view addSubview:self.controls];
    [self refresh];
    dispatch_async(dispatch_get_main_queue(), ^{ [self test]; });
}
- (void)demoToggled:(UISwitch *)toggle {
    NSString *key=self.demoKeys[(NSUInteger)toggle.tag];
    if ([key isEqualToString:SGRKeyBarArtworkShape]) SGSetInt(key,toggle.on ? 1 : 0);
    else SGSetEnabled(key,toggle.on);
    [self refresh];
}
- (void)openNative { [self.navigationController pushViewController:SGNowPlayingBarSettingsPage() animated:YES]; }
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat width = self.view.bounds.size.width - 32;
    CGFloat height = [self.preview sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)].height;
    self.preview.frame = CGRectMake(16,self.view.safeAreaInsets.top+8,width,height);
    self.controls.frame = CGRectMake(20,CGRectGetMaxY(self.preview.frame)+16,width-8,342);
}
- (void)test {
    [self.view layoutIfNeeded];
    NSArray *keys = @[SGKeyStock,SGRKeyNavbarMinimize,SGRKeyNavbarAutoSplit,SGRKeyNavbarCompact,SGRKeyBarProgress,
                     SGRKeyBarCompact,SGRKeyBarNextButton,SGRKeyBarArtworkShape,SGRHideBarConnect,SGRHideBarLike,SGRKeyBarInlineConnect];
    for (NSString *key in keys) [NSUserDefaults.standardUserDefaults removeObjectForKey:key];
    SGPrefsChanged();
    SGSetEnabled(SGRKeyNavbarMinimize, YES); SGSetEnabled(SGRKeyNavbarAutoSplit, YES);
    [self refresh];
    CGSize before = [self.preview sizeThatFits:CGSizeMake(350,CGFLOAT_MAX)];
    SGMiniPlayerPreview *mini = (SGMiniPlayerPreview *)find(self.preview,SGMiniPlayerPreview.class);
    UIView *plate = mini.subviews.firstObject;
    SGMiniPlayerPreviewState full = SGRMiniPlayerPreviewState(NO,nil);
    [self check:full.compact && full.next && full.progress && full.device && !full.like && full.twoLines text:@"expanded defaults"];
    [self check:!self.preview.minimized && !self.tab.hidden text:@"expanded tab visible"];
    [self check:mini.frame.size.width > 300 text:@"full mini player width"];
    NSString *first = mini.accessibilityValue; [mini accessibilityIncrement];
    [self check:![first isEqual:mini.accessibilityValue] text:@"sample changes without playback"];
    [mini accessibilityDecrement]; [self check:[first isEqual:mini.accessibilityValue] text:@"sample reverses"];
    UISegmentedControl *mode = (UISegmentedControl *)find(self.preview,UISegmentedControl.class);
    mode.selectedSegmentIndex=1; [mode sendActionsForControlEvents:UIControlEventValueChanged];
    [self check:self.preview.minimized && self.tab.hidden text:@"minimized sample replaces expanded bar"];
    [self check:CGSizeEqualToSize(before,[self.preview sizeThatFits:CGSizeMake(350,CGFLOAT_MAX)]) text:@"stable header height"];
    [self check:mini.frame.size.width < 300 text:@"space reserved for both tab circles"];
    [self.preview selectExpanded]; [self refresh];
    [self check:!self.preview.minimized && !self.tab.hidden text:@"full-control settings can select expanded preview"];
    [self.preview selectMinimized]; [self refresh];
    [self check:self.preview.minimized && self.tab.hidden text:@"minimized settings can select inline preview"];
    SGMiniPlayerPreviewState small = SGRMiniPlayerPreviewState(YES,nil);
    [self check:!small.next && !small.device && !small.like && !small.twoLines text:@"minimized controls follow preferences"];
    SGSetEnabled(SGRKeyBarInlineConnect,YES); [self refresh];
    [self check:SGRMiniPlayerPreviewState(YES,nil).device text:@"inline device on"];
    SGSetEnabled(SGRHideBarConnect,YES); [self refresh];
    [self check:!SGRMiniPlayerPreviewState(YES,nil).device text:@"hidden device remains hidden"];
    SGSetEnabled(SGRKeyNavbarAutoSplit,NO); CGFloat narrow = mini.frame.size.width; [self refresh];
    [self check:mini.frame.size.width > narrow text:@"no split gives card more room"];
    SGSetEnabled(SGRKeyNavbarMinimize,NO); [self refresh];
    [self check:!self.preview.minimized && ![mode isEnabledForSegmentAtIndex:1] text:@"unavailable minimize is not selectable"];
    SGSetEnabled(SGRKeyBarProgress,NO); SGSetEnabled(SGRKeyBarCompact,NO); SGSetInt(SGRKeyBarArtworkShape,1); SGSetEnabled(SGRKeyBarNextButton,NO); SGSetEnabled(SGRHideBarLike,NO);
    [self refresh]; [mini layoutIfNeeded];
    full = SGRMiniPlayerPreviewState(NO,nil);
    [self check:!full.progress && !full.compact && full.circle && !full.next && full.like text:@"changed expanded controls"];
    [self check:plate.bounds.size.height==56 && plate.subviews[1].layer.cornerRadius==18 text:@"shape and height drawn"];
    mini.frame = CGRectMake(0,0,170,62); [mini layoutIfNeeded];
    BOOL safe=YES; for(UIView *child in visibleSubviews(plate)) if (!CGRectContainsRect(plate.bounds,child.frame)) safe=NO;
    [self check:safe text:@"narrow geometry"];
    mini.semanticContentAttribute=UISemanticContentAttributeForceRightToLeft;
    [mini setNeedsLayout]; [mini layoutIfNeeded];
    [self check:CGRectGetMidX(plate.subviews[1].frame)>85 text:@"RTL geometry"];
    mini.semanticContentAttribute=UISemanticContentAttributeUnspecified;
    for (NSString *key in keys) [NSUserDefaults.standardUserDefaults removeObjectForKey:key];
    SGPrefsChanged(); SGSetEnabled(SGRKeyNavbarMinimize,YES); SGSetEnabled(SGRKeyNavbarAutoSplit,YES);
    [self refresh]; [self.preview selectMinimized]; [self refresh]; [self.view setNeedsLayout];
    for (NSString *key in @[SGRKeyTabBarColor,SGRKeyTabBarTintIntensity,SGRKeyMiniPlayerColor,SGRKeyMiniPlayerTintIntensity,
                             SGRKeyMiniPlayerFollowTrackColor,SGRKeyMiniPlayerTrackTintIntensity])
        [NSUserDefaults.standardUserDefaults removeObjectForKey:key];
    SGPrefsChanged();
    SGSetInt(SGRKeyTabBarColor,0x303080); SGRMigrateMiniPlayerTint();
    [self check:SGInt(SGRKeyMiniPlayerColor,-1)==0x303080 text:@"old dark hue migrated once"];
    SGSetInt(SGRKeyTabBarColor, SGRGlassColorAccent); SGRMigrateMiniPlayerTint();
    [self check:SGInt(SGRKeyMiniPlayerColor,-1)==0x303080 text:@"later tab color never changes mini color"];
    SGSetInt(SGRKeyMiniPlayerColor,0xCC2266);
    [self check:SGRBarTintIntensity(SGRKeyTabBarTintIntensity)==18 && SGRBarTintIntensity(SGRKeyMiniPlayerTintIntensity)==18 text:@"default subtle 18%"];
    SGSetInt(SGRKeyMiniPlayerTintIntensity,37);
    CGFloat r,g,b,a;
    for(NSNumber *percent in @[@0,@1,@2,@100]) {
        SGSetInt(SGRKeyTabBarTintIntensity,percent.integerValue);
        UIColor *tab=SGRTabBarColor();
        BOOL alphaOK=percent.integerValue==0 ? tab==nil : [tab getRed:&r green:&g blue:&b alpha:&a] && fabs(a-percent.doubleValue/100)<0.001;
        [self check:alphaOK text:[NSString stringWithFormat:@"tab tint %@%%",percent]];
        [SGRMiniPlayerColor() getRed:&r green:&g blue:&b alpha:&a];
        [self check:fabs(a-0.37)<0.001 text:@"mini intensity independent"];
        SGSetInt(SGRKeyMiniPlayerTintIntensity,percent.integerValue);
        UIColor *miniColor=SGRMiniPlayerColor();
        BOOL miniOK=percent.integerValue==0 ? miniColor==nil : [miniColor getRed:&r green:&g blue:&b alpha:&a] && fabs(a-percent.doubleValue/100)<0.001;
        [self check:miniOK text:[NSString stringWithFormat:@"mini tint %@%%",percent]];
        SGSetInt(SGRKeyMiniPlayerTintIntensity,37);
    }
    SGSetInt(SGRKeyTabBarTintIntensity,1);
    [self check:SGRTabBarInk()==UIColor.whiteColor text:@"near-clear bright accent keeps white ink"];
    SGSetEnabled(SGRKeyMiniPlayerFollowTrackColor,YES);
    SGSetInt(SGRKeyMiniPlayerTrackTintIntensity,2);
    SGRSetMiniPlayerTrackTint(nil); [self check:SGRMiniPlayerColor()==nil text:@"unavailable card paint is neutral"];
    SGRSetMiniPlayerTrackTint(UIColor.blueColor);
    UIColor *blue=SGRMiniPlayerColor(); [blue getRed:&r green:&g blue:&b alpha:&a];
    [self check:fabs(a-0.02)<0.001 && b>r text:@"original blue card paint at 2%"];
    for (NSNumber *percent in @[@0,@1,@2,@100]) {
        SGSetInt(SGRKeyMiniPlayerTrackTintIntensity,percent.integerValue);
        UIColor *track=SGRMiniPlayerColor();
        BOOL alphaOK=percent.integerValue==0 ? track==nil : [track getRed:&r green:&g blue:&b alpha:&a] && fabs(a-percent.doubleValue/100)<0.001;
        [self check:alphaOK text:[NSString stringWithFormat:@"track tint %@%%",percent]];
    }
    SGSetInt(SGRKeyMiniPlayerTrackTintIntensity,2);
    SGRSetMiniPlayerTrackTint(UIColor.redColor);
    UIColor *red=SGRMiniPlayerColor(); [red getRed:&r green:&g blue:&b alpha:&a];
    [self check:fabs(a-0.02)<0.001 && r>b && ![red isEqual:blue] text:@"updated original card paint"];
    SGRSetMiniPlayerTrackTint(nil); [self check:SGRMiniPlayerColor()==nil text:@"empty card clears tint"];
    SGSetEnabled(SGRKeyMiniPlayerFollowTrackColor,NO);
    [SGRMiniPlayerColor() getRed:&r green:&g blue:&b alpha:&a];
    [self check:fabs(a-0.37)<0.001 text:@"manual color and opacity restored"];
    UIVisualEffectView *glass=[[UIVisualEffectView alloc] initWithEffect:SGGlassEffect()];
    SGRTintMiniPlayerGlass(glass);
    UIColor *actual=[glass.effect valueForKey:@"tintColor"];
    [self check:[actual isEqual:SGRMiniPlayerColor()] text:@"real native glass gets independent mini tint"];
    SGSetInt(SGRKeyMiniPlayerTintIntensity,0); SGRTintMiniPlayerGlass(glass);
    [self check:[glass.effect valueForKey:@"tintColor"]==nil text:@"real native glass clears at 0%"];
    SGSetInt(SGRKeyTabBarTintIntensity,2); SGSetInt(SGRKeyMiniPlayerTintIntensity,18);
    [self refresh];
    // Instantiate and exercise the real native settings page and its cells.
    SGModPage *native=(SGModPage *)SGNowPlayingBarSettingsPage();
    [self.navigationController pushViewController:native animated:NO];
    [native.view layoutIfNeeded]; [native.tableView reloadData]; [native.tableView layoutIfNeeded];
    UITableViewCell *cell=[native tableView:native.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
    SGMiniPlayerPreview *nativeMini=(SGMiniPlayerPreview *)find(cell,SGMiniPlayerPreview.class);
    [self check:nativeMini!=nil text:@"native page contains real preview cell"];
    [cell layoutIfNeeded]; [nativeMini layoutIfNeeded];
    UIView *nativePlate=nativeMini.subviews.firstObject;
    NSUInteger initialCount=visibleSubviews(nativePlate).count;
    SGSetEnabled(SGHideBarConnect,YES);
    SGSetFlagOverride(@"ios-feature-nowplayingbar.two_lines_information_unit",@YES);
    SGSetFlagOverride(@"ios-feature-nowplayingbar.queue_badge",@YES);
    UITableViewCell *changedCell=[native tableView:native.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
    SGMiniPlayerPreview *changedMini=(SGMiniPlayerPreview *)find(changedCell,SGMiniPlayerPreview.class);
    [changedCell layoutIfNeeded]; [changedMini layoutIfNeeded];
    [self check:[changedMini.accessibilityValue containsString:@"The Weeknd"] text:@"native two-line sample follows stored option"];
    [self check:visibleSubviews(changedMini.subviews.firstObject).count>=initialCount text:@"native sample reflects configured controls"];
    SGSetEnabled(SGHideBarConnect,NO);
    SGSetFlagOverride(@"ios-feature-nowplayingbar.two_lines_information_unit",nil);
    SGSetFlagOverride(@"ios-feature-nowplayingbar.queue_badge",nil);
    [self.navigationController popViewControllerAnimated:NO];
    NSString *report = [NSString stringWithFormat:@"%@\n%lu checks, %lu failures\n",[self.results componentsJoinedByString:@"\n"],(unsigned long)self.results.count,(unsigned long)self.failures];
    [report writeToFile:[NSTemporaryDirectory() stringByAppendingPathComponent:@"verification.txt"] atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    NSLog(@"%@",report);
}
@end

@interface App : UIResponder <UIApplicationDelegate>
@property(nonatomic,strong) UIWindow *window;
@end
@implementation App
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
    self.window=[[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.rootViewController=[[UINavigationController alloc] initWithRootViewController:[Demo new]];
    [self.window makeKeyAndVisible];
    return YES;
}
@end
int main(int argc,char **argv) { @autoreleasepool { return UIApplicationMain(argc,argv,nil,NSStringFromClass(App.class)); } }
