#import <UIKit/UIKit.h>
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Shared/AudioEffects/AudioEffects.h"
#import "Shared/Ambient/AmbientSettings.h"
#import "Shared/Ambient/AmbientScenes.h"
extern NSUInteger applyAmbient,applyOther;
static NSUInteger pass,fail;static NSMutableString *report;
static void check(BOOL condition,NSString *name) {
    [report appendFormat:@"%@ %@\n",condition?@"PASS":@"FAIL",name]; if(condition)pass++;else fail++;
}
@interface AppDelegate:UIResponder<UIApplicationDelegate>
@property(nonatomic,strong) UIWindow *window;
@property(nonatomic,strong) SGModPage *page;
@end
@implementation AppDelegate
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
    for(NSString *key in @[SGKeyAmbientScene,SGKeyAmbientCustomMix,SGKeyDSP,SGKeyDSPAmbient,SGKeyDSPAmbientSound,SGKeyDSPAmbientLevel,SGKeyDSPReverb]) [NSUserDefaults.standardUserDefaults removeObjectForKey:key];
    self.window=[[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];self.window.overrideUserInterfaceStyle=UIUserInterfaceStyleDark;
    self.page=(SGModPage*)SGAmbientSettingsPage();self.window.rootViewController=[[UINavigationController alloc]initWithRootViewController:self.page];[self.window makeKeyAndVisible];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),dispatch_get_main_queue(),^{[self check];});return YES;
}
- (void)check {
    report=[NSMutableString string];
    check([SGAmbientSummary() isEqualToString:@"Off"],@"initially off");
    check(!SGDSPSwitch(SGKeyDSP),@"master initially off");
    __block NSUInteger count=0;
    for(NSInteger j=0;j<6;j++){
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(j*.75*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
            UIButton *b=(id)SGFirstView(self.page.view,^BOOL(UIView*v){return [v.accessibilityIdentifier isEqualToString:[NSString stringWithFormat:@"ambient-sound-%ld",(long)j]];});
            check(b!=nil,@"sound card attached");
            [b sendActionsForControlEvents:UIControlEventTouchUpInside];
            check(SGDSPNumber(SGKeyDSPAmbientSound)==j,@"shared sound key changed");
            check((b.accessibilityTraits&UIAccessibilityTraitSelected)!=0,@"selected card announced");
            count++;
            if(count==6){
                SGModRow *on=self.page.settingsSections[0].rows[0],*level=self.page.settingsSections[0].rows[1];
                check(!SGDSPSwitch(SGKeyDSPAmbient),@"choosing never enables ambient mix");
                check(!SGDSPSwitch(SGKeyDSP),@"choosing never enables master");
                SGSetEnabled(on.key,YES);on.changed(YES);
                check(SGDSPSwitch(SGKeyDSPAmbient)&&!SGDSPSwitch(SGKeyDSP),@"switch stores without enabling other effects");
                check([SGAmbientSummary() isEqualToString:@"Off"],@"master off not falsely shown active");
                level.setNumber(0);check(SGDSPNumber(SGKeyDSPAmbientLevel)==0,@"zero level");
                level.setNumber(1);check(SGDSPNumber(SGKeyDSPAmbientLevel)==1,@"one percent level");
                level.setNumber(100);check(SGDSPNumber(SGKeyDSPAmbientLevel)==100,@"100 percent level");
                level.setNumber(47);check(SGDSPNumber(SGKeyDSPAmbientLevel)==47,@"level storage");
                check(!SGDSPSwitch(SGKeyDSPReverb),@"reverb unchanged");
                check(applyOther==0 && applyAmbient==11,@"only ambient application callback");
                SGSetEnabled(SGKeyDSP,YES);check([SGAmbientSummary() isEqualToString:@"Brown noise"],@"master enabled summary");
                // External selection in the existing DSP settings is reflected when returning to this page.
                SGDSPSetNumber(SGKeyDSPAmbientSound,1);[self.page viewWillAppear:NO];
                UIButton *waves=(id)SGFirstView(self.page.view,^BOOL(UIView*v){return [v.accessibilityIdentifier isEqualToString:@"ambient-sound-1"];});
                check((waves.accessibilityTraits&UIAccessibilityTraitSelected)!=0,@"reads changes from other page");
                check([SGAmbientSummary() isEqualToString:@"Waves"],@"summary reflects shared preference");
                [report appendFormat:@"%lu/%lu passed\n",(unsigned long)pass,(unsigned long)(pass+fail)];
                [report writeToFile:[NSTemporaryDirectory() stringByAppendingPathComponent:@"verification.txt"] atomically:YES encoding:NSUTF8StringEncoding error:nil];NSLog(@"%@",report);
            }
        });
    }
}
@end
int main(int argc,char **argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(AppDelegate.class));}}
