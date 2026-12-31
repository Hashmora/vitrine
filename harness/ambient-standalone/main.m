#import <UIKit/UIKit.h>
#import <AVFAudio/AVFAudio.h>
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Shared/AudioEffects/AudioEffects.h"
#import "Shared/Ambient/AmbientSettings.h"
#import "Shared/Ambient/AmbientScenes.h"
#import "Shared/Ambient/AmbientRenderer.h"
#import "Shared/Ambient/AmbientStandalone.h"
#include <math.h>

static NSUInteger pass,fail;static NSMutableString *report;
static void check(BOOL condition,NSString *name){[report appendFormat:@"%@ %@\n",condition?@"PASS":@"FAIL",name];if(condition)pass++;else fail++;}
static double rms(float *a,int n){double sum=0;for(int i=0;i<n;i++)sum+=a[i]*a[i];return sqrt(sum/n);}
static BOOL bounded(float *a,int n){for(int i=0;i<n;i++)if(!isfinite(a[i])||fabs(a[i])>.900001)return NO;return YES;}
static BOOL exactSilence(float*a,int n){for(int i=0;i<n;i++)if(a[i]!=0)return NO;return YES;}

static void rendererChecks(void){
    enum {N=4096};float l[N],r[N],baselineL[N],baselineR[N];
    check(SGAmbientRenderCreate(NAN,0,50)==NULL,@"invalid rate rejected");
    for(double rate=44100;rate<=48000;rate+=3900){
        for(int sound=0;sound<6;sound++){
            SGAmbientRenderState *s=SGAmbientRenderCreate(rate,sound,100);
            check(s!=NULL,@"renderer allocated");
            SGAmbientRender(s,l,r,N);SGAmbientRender(s,l,r,N);
            check(bounded(l,N)&&bounded(r,N)&&rms(l,N)>.0005,@"finite bounded original noise");
            check(memcmp(l,r,sizeof l)!=0,@"stereo independent");
            SGAmbientRenderSelect(s,sound,0);SGAmbientRender(s,l,r,N);SGAmbientRender(s,l,r,N);
            check(exactSilence(l,N)&&exactSilence(r,N),@"zero is exact silent");
            SGAmbientRenderFree(s);
        }
    }
    SGAmbientRenderState *a=SGAmbientRenderCreate(48000,3,100),*b=SGAmbientRenderCreate(48000,3,100);
    SGAmbientRender(a,l,r,N);SGAmbientRender(b,baselineL,baselineR,N);
    SGAmbientRenderSelect(a,1,100);SGAmbientRender(a,l,r,N);SGAmbientRender(b,baselineL,baselineR,N);
    check(l[0]==baselineL[0]&&r[0]==baselineR[0],@"crossfade starts at uninterrupted old sample");
    for(int n=0;n<40;n++){SGAmbientRenderSelect(a,n%6,n%3==0?100:43);SGAmbientRender(a,l,r,128);}
    check(bounded(l,128)&&bounded(r,128),@"rapid changes remain finite");
    SGAmbientRenderFree(a);SGAmbientRenderFree(b);
}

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
- (void)demo {
    // Animate the real page controls and manually render the real source node; no samples go to speakers.
    SGModRow *standalone=self.page.settingsSections[1].rows[0],*timer=self.page.settingsSections[1].rows[1],*level=self.page.settingsSections[0].rows[1];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(1*NSEC_PER_SEC)),dispatch_get_main_queue(),^{standalone.action();float l[4096],r[4096];SGAmbientStandaloneRenderTest(l,r,4096);});
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(2.5*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
        UIButton *card=(id)SGFirstView(self.page.view,^BOOL(UIView*v){return [v.accessibilityIdentifier isEqualToString:@"ambient-sound-1"];});
        [card sendActionsForControlEvents:UIControlEventTouchUpInside];level.setNumber(35);timer.chosen(2);
        [self.page.tableView reloadData];float l[4096],r[4096];SGAmbientStandaloneRenderTest(l,r,4096);
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(5.8*NSEC_PER_SEC)),dispatch_get_main_queue(),^{standalone.action();});
}
- (void)tests {
    report=[NSMutableString string];rendererChecks();
    SGSetEnabled(SGKeyDSP,YES);SGSetEnabled(SGKeyDSPAmbient,YES);NSError *error=nil;
    check(!SGAmbientStandaloneStart(&error)&&error!=nil,@"mix excludes duplicate independent engine");
    SGSetEnabled(SGKeyDSPAmbient,NO);SGSetEnabled(SGKeyDSP,NO);SGDSPSetNumber(SGKeyDSPAmbientLevel,75);
    SGModRow *standalone=self.page.settingsSections[1].rows[0],*timer=self.page.settingsSections[1].rows[1];
    check([standalone.value() isEqualToString:@"Start"],@"standalone row initially stopped");
    standalone.action();check(SGAmbientStandaloneRunning(),@"actual row starts AVAudioEngine offline");
    check([standalone.value() isEqualToString:@"Stop"],@"standalone row offers stop");
    float l[4096],r[4096]; BOOL ok=SGAmbientStandaloneRenderTest(l,r,4096);ok=SGAmbientStandaloneRenderTest(l,r,4096)&&ok;
    check(ok&&bounded(l,4096)&&rms(l,4096)>.0005,@"AVAudioSourceNode outputs own noise in manual render");
    check(!SGDSPSwitch(SGKeyDSP)&&!SGDSPSwitch(SGKeyDSPAmbient),@"standalone does not turn on music mixing");
    UIButton *card=(id)SGFirstView(self.page.view,^BOOL(UIView*v){return [v.accessibilityIdentifier isEqualToString:@"ambient-sound-3"];});
    [card sendActionsForControlEvents:UIControlEventTouchUpInside];
    check(SGAmbientStandaloneRenderTest(l,r,4096)&&bounded(l,4096),@"actual tile changes playing noise");
    SGModRow *level=self.page.settingsSections[0].rows[1];
    level.setNumber(0);SGAmbientStandaloneRenderTest(l,r,4096);ok=SGAmbientStandaloneRenderTest(l,r,4096);
    check(ok&&exactSilence(l,4096)&&exactSilence(r,4096),@"actual level control reaches silence");
    level.setNumber(35);SGAmbientStandaloneRenderTest(l,r,4096);ok=SGAmbientStandaloneRenderTest(l,r,4096);
    check(ok&&rms(l,4096)>.0005,@"volume restored");
    timer.chosen(1);check(SGAmbientStandaloneTimerMinutes()==15,@"timer menu stores ephemeral duration");
    SGAmbientStandaloneFireTimerTest();check(!SGAmbientStandaloneRunning(),@"timer callback stops");
    // User can restart before the earlier scheduled fade disposal.
    check(SGAmbientStandaloneStart(nil),@"restart before previous fade finishes");
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(1.7*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
        check(SGAmbientStandaloneRunning(),@"stale disposal did not stop new engine");
        SGSetEnabled(SGKeyDSP,YES);SGSetEnabled(SGKeyDSPAmbient,YES);SGAmbientStandaloneRefresh();
        check(!SGAmbientStandaloneRunning(),@"mix change stops standalone");
        SGSetEnabled(SGKeyDSP,NO);SGSetEnabled(SGKeyDSPAmbient,NO);
        check(SGAmbientStandaloneStart(nil),@"restart independent");
        [NSNotificationCenter.defaultCenter postNotificationName:AVAudioSessionRouteChangeNotification object:AVAudioSession.sharedInstance userInfo:@{AVAudioSessionRouteChangeReasonKey:@(AVAudioSessionRouteChangeReasonOldDeviceUnavailable)}];
        dispatch_async(dispatch_get_main_queue(),^{
            check(!SGAmbientStandaloneRunning(),@"route removal immediately stops");
            [NSNotificationCenter.defaultCenter postNotificationName:AVAudioSessionRouteChangeNotification object:AVAudioSession.sharedInstance userInfo:@{AVAudioSessionRouteChangeReasonKey:@(AVAudioSessionRouteChangeReasonNewDeviceAvailable)}];
            dispatch_async(dispatch_get_main_queue(),^{
                check(!SGAmbientStandaloneRunning(),@"new route does not restart");
                check(SGAmbientStandaloneStart(nil),@"start before interruption");
                [NSNotificationCenter.defaultCenter postNotificationName:AVAudioSessionInterruptionNotification object:AVAudioSession.sharedInstance userInfo:@{AVAudioSessionInterruptionTypeKey:@(AVAudioSessionInterruptionTypeBegan)}];
                dispatch_async(dispatch_get_main_queue(),^{
                    check(!SGAmbientStandaloneRunning(),@"interruption begins: stopped");
                    [NSNotificationCenter.defaultCenter postNotificationName:AVAudioSessionInterruptionNotification object:AVAudioSession.sharedInstance userInfo:@{AVAudioSessionInterruptionTypeKey:@(AVAudioSessionInterruptionTypeEnded)}];
                    dispatch_async(dispatch_get_main_queue(),^{
                        check(!SGAmbientStandaloneRunning(),@"interruption end does not restart");
                        check(SGAmbientStandaloneStart(nil),@"start before background");
                        [NSNotificationCenter.defaultCenter postNotificationName:UIApplicationDidEnterBackgroundNotification object:UIApplication.sharedApplication];
                        dispatch_async(dispatch_get_main_queue(),^{
                            check(!SGAmbientStandaloneRunning(),@"background stops foreground-only playback");
                            [report appendFormat:@"%lu/%lu passed\n",(unsigned long)pass,(unsigned long)(pass+fail)];
                            [report writeToFile:[NSTemporaryDirectory() stringByAppendingPathComponent:@"verification.txt"] atomically:YES encoding:NSUTF8StringEncoding error:nil];NSLog(@"%@",report);
                        });
                    });
                });
            });
        });
    });
}
@end
int main(int argc,char **argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(AppDelegate.class));}}
