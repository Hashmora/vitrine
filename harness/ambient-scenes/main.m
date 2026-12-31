#import <UIKit/UIKit.h>
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Shared/AudioEffects/AudioEffects.h"
#import "Shared/Ambient/AmbientSettings.h"
#import "Shared/Ambient/AmbientStandalone.h"
#import "Shared/Ambient/AmbientScenes.h"
#import "Shared/Ambient/AmbientRenderer.h"
#include <math.h>

static NSUInteger pass,fail;static NSMutableString *report;
static void check(BOOL condition,NSString *name){[report appendFormat:@"%@ %@\n",condition?@"PASS":@"FAIL",name];if(condition)pass++;else fail++;}
static BOOL bounded(float *a,int n){for(int i=0;i<n;i++)if(!isfinite(a[i])||fabs(a[i])>.900001)return NO;return YES;}
static double rms(float *a,int n){double sum=0;for(int i=0;i<n;i++)sum+=a[i]*a[i];return sqrt(sum/n);}
static BOOL zero(float*a,int n){for(int i=0;i<n;i++)if(a[i]!=0)return NO;return YES;}
@interface AppDelegate:UIResponder<UIApplicationDelegate>
@property(nonatomic,strong) UIWindow *window;
@property(nonatomic,strong) SGModPage *page;
@end
@implementation AppDelegate
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
    for(NSString *key in @[SGKeyAmbientScene,SGKeyAmbientCustomMix,SGKeyDSP,SGKeyDSPAmbient,SGKeyDSPAmbientSound,SGKeyDSPAmbientLevel]) [NSUserDefaults.standardUserDefaults removeObjectForKey:key];
    self.window=[[UIWindow alloc]initWithFrame:UIScreen.mainScreen.bounds];self.window.overrideUserInterfaceStyle=UIUserInterfaceStyleDark;
    self.page=(SGModPage*)SGAmbientSettingsPage();self.window.rootViewController=[[UINavigationController alloc]initWithRootViewController:self.page];[self.window makeKeyAndVisible];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),dispatch_get_main_queue(),^{if([NSProcessInfo.processInfo.arguments containsObject:@"demo"])[self demo];else [self tests];});return YES;
}
- (UIButton *)card:(NSInteger)i {
    return (id)SGFirstView(self.page.view,^BOOL(UIView*v){return [v.accessibilityIdentifier isEqualToString:[NSString stringWithFormat:@"ambient-sound-%ld",(long)i]];});
}
- (void)demo {
    SGModRow *scene=self.page.settingsSections[2].rows[0];NSArray<SGModRow*> *layers=self.page.settingsSections[3].rows;
    [self.page.tableView scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:2] atScrollPosition:UITableViewScrollPositionMiddle animated:YES];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(1*NSEC_PER_SEC)),dispatch_get_main_queue(),^{scene.setSegmentIndex(SGAmbientCoast);[self.page.tableView reloadData];});
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(2.6*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
        scene.setSegmentIndex(SGAmbientCustom);[self.page.tableView reloadData];[self.page.tableView layoutIfNeeded];
        [self.page.tableView scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:3] atScrollPosition:UITableViewScrollPositionMiddle animated:YES];
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(4.0*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
        layers[0].setNumber(37);layers[1].setNumber(20);layers[4].setNumber(62);[self.page.tableView reloadData];
        [self.page.tableView scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:1 inSection:3] atScrollPosition:UITableViewScrollPositionMiddle animated:YES];
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(6*NSEC_PER_SEC)),dispatch_get_main_queue(),^{scene.setSegmentIndex(SGAmbientFocus);[self.page.tableView reloadData];});
}
- (void)tests {
    report=[NSMutableString string];uint8_t w[6];SGAmbientSceneWeights(w);
    check(SGAmbientSceneNow()==SGAmbientSingle&&w[0]==100,@"migration preserves existing single sound");
    SGModRow *scene=self.page.settingsSections[2].rows[0];NSArray<SGModRow*> *layers=self.page.settingsSections[3].rows;
    check(scene.setSegmentIndex!=nil&&layers.count==6,@"actual scene picture row and six layer sliders");
    check(!layers[0].visible(),@"custom sliders hidden for single sound");
    scene.setSegmentIndex(SGAmbientRainWindow);SGAmbientSceneWeights(w);
    check(w[0]==70&&w[2]==24,@"Rain window preset weights");
    check(([self card:0].accessibilityTraits&UIAccessibilityTraitSelected)!=0&&([self card:2].accessibilityTraits&UIAccessibilityTraitSelected)!=0,@"multiple active cards");
    scene.setSegmentIndex(SGAmbientCoast);SGAmbientSceneWeights(w);check(w[1]==75&&w[0]==0,@"Coast preset weights");
    scene.setSegmentIndex(SGAmbientFocus);SGAmbientSceneWeights(w);check(w[4]==55&&w[5]==34,@"Focus preset weights");
    scene.setSegmentIndex(SGAmbientCustom);check(layers[0].visible(),@"custom sliders visible");
    for(int i=0;i<6;i++)layers[i].setNumber(i==0?37:i==4?62:0);
    SGAmbientCustomWeights(w);check(w[0]==37&&w[4]==62&&w[2]==0,@"six custom layer values saved");
    scene.setSegmentIndex(SGAmbientCoast);scene.setSegmentIndex(SGAmbientCustom);SGAmbientSceneWeights(w);
    check(w[0]==37&&w[4]==62,@"custom weights survive preset switching");
    SGSetInt(SGKeyAmbientCustomMix,-1);SGAmbientCustomWeights(w);check(w[0]==60&&w[2]==20,@"invalid packed values default safely");
    SGSetInt(SGKeyAmbientCustomMix,127);SGAmbientCustomWeights(w);check(w[0]==100,@"invalid layer percent clamps");
    SGAmbientSetCustomLayer(0,37);SGAmbientSetCustomLayer(4,62);
    check(!SGDSPSwitch(SGKeyDSPAmbient)&&!SGDSPSwitch(SGKeyDSP),@"selecting scene never enables DSP");
    SGModRow *play=self.page.settingsSections[1].rows[0];play.action();check(SGAmbientStandaloneRunning(),@"actual standalone start with custom scene");
    float l[4096],r[4096];BOOL ok=SGAmbientStandaloneRenderTest(l,r,4096);ok=SGAmbientStandaloneRenderTest(l,r,4096)&&ok;
    check(ok&&bounded(l,4096)&&rms(l,4096)>.0005,@"actual manual source node produces blended noise");
    check([SGAmbientSummary() isEqualToString:@"Custom"],@"summary reflects active standalone scene");
    for(int i=0;i<6;i++)layers[i].setNumber(0);SGAmbientStandaloneRenderTest(l,r,4096);ok=SGAmbientStandaloneRenderTest(l,r,4096);
    check(ok&&zero(l,4096)&&zero(r,4096),@"all custom layers zero yields exact silence");
    for(int i=0;i<6;i++)layers[i].setNumber(100);
    SGAmbientStandaloneRenderTest(l,r,4096);ok=SGAmbientStandaloneRenderTest(l,r,4096);
    check(ok&&bounded(l,4096)&&bounded(r,4096)&&rms(l,4096)>.0005,@"six maximum layers normalized, finite");
    SGAmbientRenderState *a=SGAmbientRenderCreate(48000,3,100),*b=SGAmbientRenderCreate(48000,3,100);
    SGAmbientRender(a,l,r,4096);float bl[4096],br[4096];SGAmbientRender(b,bl,br,4096);
    uint8_t all[6]={100,100,100,100,100,100};SGAmbientRenderSetMix(a,all,100);
    SGAmbientRender(a,l,r,4096);SGAmbientRender(b,bl,br,4096);
    check(l[0]==bl[0]&&r[0]==br[0],@"layer transition begins at previous sample");
    SGAmbientRenderFree(a);SGAmbientRenderFree(b);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(2*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
        [self card:1].accessibilityValue=nil;[[self card:1] sendActionsForControlEvents:UIControlEventTouchUpInside];
        check(SGAmbientSceneNow()==SGAmbientSingle&&SGDSPNumber(SGKeyDSPAmbientSound)==1,@"single tile exits scene");
        check(SGAmbientStandaloneRunning(),@"scene/sound selection keeps independent engine running");
        scene.setSegmentIndex(SGAmbientCoast);check([SGAmbientSummary() isEqualToString:@"Coast"],@"Coast active summary");
        [self.page.tableView reloadData];float ml[4096],mr[4096];
        check(SGAmbientStandaloneRenderTest(ml,mr,4096)&&bounded(ml,4096),@"scene change while playing");
        [report appendFormat:@"%lu/%lu passed\n",(unsigned long)pass,(unsigned long)(pass+fail)];
        [report writeToFile:[NSTemporaryDirectory() stringByAppendingPathComponent:@"verification.txt"] atomically:YES encoding:NSUTF8StringEncoding error:nil];NSLog(@"%@",report);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(2*NSEC_PER_SEC)),dispatch_get_main_queue(),^{play.action();});
    });
}
@end
int main(int argc,char **argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(AppDelegate.class));}}
