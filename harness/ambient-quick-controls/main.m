#import <UIKit/UIKit.h>
#import "Core/SGCore.h"
#import "Shared/AudioEffects/AudioEffects.h"
#import "Shared/Ambient/AmbientSettings.h"
extern NSUInteger applyAmbient,applyOther;
static NSUInteger pass,fail;static NSMutableString *report;
static void check(BOOL condition,NSString *name){[report appendFormat:@"%@ %@\n",condition?@"PASS":@"FAIL",name];if(condition)pass++;else fail++;}
static void fire(UIAction *action){UIButton *b=[UIButton buttonWithType:UIButtonTypeSystem];[b addAction:action forControlEvents:UIControlEventPrimaryActionTriggered];[b sendActionsForControlEvents:UIControlEventPrimaryActionTriggered];}
@interface AppDelegate:UIResponder<UIApplicationDelegate>
@property(nonatomic,strong) UIWindow *window;
@property(nonatomic,strong) UIViewController *root;
@property(nonatomic,strong) UIButton *home,*player;
@end
@implementation AppDelegate
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
    for(NSString *key in @[SGKeyDSP,SGKeyDSPAmbient,SGKeyDSPAmbientSound,SGKeyDSPAmbientLevel,SGKeyDSPReverb]) [NSUserDefaults.standardUserDefaults removeObjectForKey:key];
    self.window=[[UIWindow alloc]initWithFrame:UIScreen.mainScreen.bounds];self.window.overrideUserInterfaceStyle=UIUserInterfaceStyleDark;
    self.root=[UIViewController new];self.root.title=@"Quick controls";self.root.view.backgroundColor=UIColor.blackColor;
    self.home=[UIButton buttonWithType:UIButtonTypeSystem];[self.home setTitle:@"Home menu" forState:UIControlStateNormal];self.home.showsMenuAsPrimaryAction=YES;
    self.player=[UIButton buttonWithType:UIButtonTypeSystem];[self.player setTitle:@"Now Playing menu" forState:UIControlStateNormal];self.player.showsMenuAsPrimaryAction=YES;
    UIStackView *stack=[[UIStackView alloc]initWithArrangedSubviews:@[self.home,self.player]];
    stack.axis=UILayoutConstraintAxisVertical;stack.spacing=24;stack.translatesAutoresizingMaskIntoConstraints=NO;[self.root.view addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[[stack.centerXAnchor constraintEqualToAnchor:self.root.view.centerXAnchor],[stack.centerYAnchor constraintEqualToAnchor:self.root.view.centerYAnchor]]];
    self.window.rootViewController=[[UINavigationController alloc]initWithRootViewController:self.root];[self.window makeKeyAndVisible];
    __weak typeof(self) weak=self;void (^open)(void)=^{[weak.root presentViewController:SGAmbientQuickController() animated:YES completion:nil];};
    self.home.menu=[UIMenu menuWithChildren:@[SGAmbientQuickMenu(open)]];self.player.menu=[UIMenu menuWithChildren:@[SGAmbientQuickMenu(open)]];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(2.5*NSEC_PER_SEC)),dispatch_get_main_queue(),^{[self verify:open];});return YES;
}
- (void)verify:(void(^)(void))open {
    report=[NSMutableString string];
    UIMenu *menu=SGAmbientQuickMenu(open);UIAction *toggle=(id)menu.children[0];
    check(menu.children.count==4,@"quick menu includes power, sound, level and settings");
    check(toggle.attributes&UIMenuElementAttributesDisabled,@"power disabled while master off");
    check([menu.subtitle isEqualToString:@"Off"],@"menu does not claim playing");
    UIMenu *sounds=(id)menu.children[1],*levels=(id)menu.children[2];
    check(sounds.children.count==6 && levels.children.count==6,@"all sound and level choices");
    fire((id)sounds.children[4]);check(SGDSPNumber(SGKeyDSPAmbientSound)==4,@"actual sound action");
    fire((id)levels.children[2]);check(SGDSPNumber(SGKeyDSPAmbientLevel)==25,@"actual level action");
    check(!SGDSPSwitch(SGKeyDSP)&&!SGDSPSwitch(SGKeyDSPAmbient),@"no implicit start");
    SGSetEnabled(SGKeyDSP,YES);menu=SGAmbientQuickMenu(open);toggle=(id)menu.children[0];
    check(!(toggle.attributes&UIMenuElementAttributesDisabled),@"master on permits toggle");
    fire(toggle);check(SGDSPSwitch(SGKeyDSPAmbient),@"actual enable action");
    UIMenu *fresh=SGAmbientQuickMenu(open);check([fresh.subtitle isEqualToString:@"Pink noise"],@"new menu state");
    check(((UIAction*)((UIMenu*)fresh.children[1]).children[4]).state==UIMenuElementStateOn,@"selected sound check");
    check(((UIAction*)((UIMenu*)fresh.children[2]).children[2]).state==UIMenuElementStateOn,@"selected level check");
    fire((id)fresh.children[0]);check(!SGDSPSwitch(SGKeyDSPAmbient),@"actual off action");
    SGSetEnabled(SGKeyDSP,NO);fire(toggle);check(!SGDSPSwitch(SGKeyDSPAmbient),@"stale toggle rechecks gate");
    check(!SGDSPSwitch(SGKeyDSPReverb)&&applyOther==0,@"no other effect applied");
    fire((id)SGAmbientQuickMenu(nil).children[3]);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(.8*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
        UINavigationController *nav=(id)self.root.presentedViewController;
        check([nav isKindOfClass:UINavigationController.class],@"actual settings action opens sheet");
        check([nav.topViewController.title isEqualToString:@"Ambient sound"],@"same page as Settings");
        check(nav.topViewController.navigationItem.rightBarButtonItem!=nil,@"native Done");
        [report appendFormat:@"%lu/%lu passed\n",(unsigned long)pass,(unsigned long)(pass+fail)];
        [report writeToFile:[NSTemporaryDirectory() stringByAppendingPathComponent:@"verification.txt"] atomically:YES encoding:NSUTF8StringEncoding error:nil];NSLog(@"%@",report);
    });
}
@end
int main(int argc,char **argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(AppDelegate.class));}}
