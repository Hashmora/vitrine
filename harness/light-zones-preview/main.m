#import <UIKit/UIKit.h>
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Redesigned/Player/Lighting/LightZones.h"
static NSUInteger pass,fail;static NSMutableString *report;
static void check(BOOL condition,NSString *name){[report appendFormat:@"%@ %@\n",condition?@"PASS":@"FAIL",name];if(condition)pass++;else fail++;}
@interface AppDelegate:UIResponder<UIApplicationDelegate>
@property(nonatomic,strong) UIWindow *window;
@property(nonatomic,strong) SGModPage *page;
@end
@implementation AppDelegate
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options{
    SGRLightResetAll();self.window=[[UIWindow alloc]initWithFrame:UIScreen.mainScreen.bounds];self.window.overrideUserInterfaceStyle=UIUserInterfaceStyleDark;
    self.page=(SGModPage*)SGRLightSettingsPage();self.window.rootViewController=[[UINavigationController alloc]initWithRootViewController:self.page];[self.window makeKeyAndVisible];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),dispatch_get_main_queue(),^{if([NSProcessInfo.processInfo.arguments containsObject:@"demo"])[self demo];else [self tests];});return YES;
}
- (UIButton *)button:(NSInteger)zone{return (id)SGFirstView(self.page.view,^BOOL(UIView*v){return [v.accessibilityIdentifier isEqualToString:[NSString stringWithFormat:@"light-zone-%ld",(long)zone]];});}
- (void)selectZone:(NSInteger)zone{[[self button:zone] sendActionsForControlEvents:UIControlEventTouchUpInside];}
- (void)master:(BOOL)on{SGModRow *r=self.page.settingsSections[0].rows[0];SGSetEnabled(r.key,on);r.changed(on);[self.page.tableView reloadData];}
- (SGRLightDecoration *)lights{return (id)SGFirstView(self.page.view,^BOOL(UIView*v){return[v isKindOfClass:SGRLightDecoration.class];});}
- (void)demo {
    [self master:YES];
    NSArray<SGModRow*> *rows=self.page.settingsSections[1].rows;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(1*NSEC_PER_SEC)),dispatch_get_main_queue(),^{[self selectZone:0];rows[2].setNumber(65);rows[3].setNumber(80);[self.page.tableView reloadData];});
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(2.6*NSEC_PER_SEC)),dispatch_get_main_queue(),^{[self selectZone:1];rows[2].setNumber(80);rows[4].chosen(1);[self.page.tableView reloadData];});
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(4.2*NSEC_PER_SEC)),dispatch_get_main_queue(),^{[self selectZone:2];rows[0].chosen(1);rows[2].setNumber(66);[self.page.tableView reloadData];});
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(5.8*NSEC_PER_SEC)),dispatch_get_main_queue(),^{[self selectZone:3];rows[0].chosen(2);rows[2].setNumber(60);[self.page.tableView reloadData];});
}
- (void)tests {
    report=[NSMutableString string];check(!SGRLightEnabled(),@"master defaults off");
    SGRLightDecoration *lights=[self lights];check(lights&&!lights.userInteractionEnabled,@"actual decoration never intercepts touches");
    check(lights.layer.sublayers.count==4,@"four independent decorative layers");
    for(CALayer*l in lights.layer.sublayers)check(l.hidden,@"master off hides layer");
    [self master:YES];check(SGRLightEnabled(),@"actual master switch");
    NSArray<SGModRow *> *rows=self.page.settingsSections[1].rows;
    for(int i=0;i<4;i++){
        UIButton *b=[self button:i];check(b!=nil,@"actual zone button attached");[self selectZone:i];
        check((b.accessibilityTraits&UIAccessibilityTraitSelected)!=0,@"selected zone accessible");
        rows[0].chosen(1);rows[2].setNumber(31+i*10);rows[3].setNumber(20+i*10);
        SGRLightSpec s=SGRLightRead(i);check(s.mode==SGRLightUniform&&s.intensity==31+i*10&&s.spread==20+i*10,@"zone mode strength spread stored");
    }
    for(int i=0;i<4;i++)check(SGRLightRead(i).intensity==31+i*10,@"zones do not overwrite each other");
    for(CALayer*l in lights.layer.sublayers)check(!l.hidden,@"all four can coexist");
    [self selectZone:2];rows[0].chosen(2);check(!rows[1].visible(),@"artwork mode hides uniform color");
    rows[0].chosen(1);check(rows[1].visible(),@"uniform mode offers color picker");
    rows[4].chosen(1);check(rows[5].visible(),@"pulse exposes speed");
    rows[5].setNumber(75);check(SGRLightRead(SGRLightArtwork).pulse&&SGRLightRead(SGRLightArtwork).speed==75,@"pulse independent and stored");
    lights.motionAllowed=NO;BOOL noAnim=YES;for(CALayer*l in lights.layer.sublayers)noAnim&=l.animationKeys.count==0;check(noAnim,@"static mode has no pulse animation");
    lights.motionAllowed=YES;
    SGRLightSpec bad=SGRLightRead(SGRLightEdge);bad.intensity=900;bad.spread=-50;bad.speed=900;SGRLightWrite(SGRLightEdge,bad);
    bad=SGRLightRead(SGRLightEdge);check(bad.intensity==100&&bad.spread==0&&bad.speed==100,@"input clamped");
    UIView *preview=SGFirstView(self.page.view,^BOOL(UIView*v){return[v.accessibilityIdentifier isEqualToString:@"light-zone-preview"];});
    CGRect old=preview.frame;for(CGFloat w=320;w<=840;w+=520){preview.frame=CGRectMake(0,0,w,248);[preview layoutIfNeeded];BOOL fits=YES;for(int z=0;z<4;z++){UIButton*b=[self button:z];fits&=CGRectContainsRect(preview.bounds,b.frame)&&b.frame.size.height>=44;}check(fits,@"compact and wide preview touch targets fit");}preview.frame=old;[preview layoutIfNeeded];
    rows[1].action();
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(.8*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
        UINavigationController *pickerNav=(id)self.window.rootViewController.presentedViewController;
        UIColorPickerViewController *picker=(id)pickerNav.topViewController;
        check([picker isKindOfClass:UIColorPickerViewController.class],@"actual native color picker");
        if([picker isKindOfClass:UIColorPickerViewController.class]){
            picker.selectedColor=SGColorRGB(0x5480CE);UIBarButtonItem *done=picker.navigationItem.rightBarButtonItem;
            [UIApplication.sharedApplication sendAction:done.action to:done.target from:done forEvent:nil];
        }
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(.6*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
            check(SGRLightRead(SGRLightArtwork).rgb==0x5480CE,@"native picker persisted focused zone");
            check(SGRLightRead(SGRLightRim).rgb!=0x5480CE,@"other zones remain separate");
            SGModRow *reset=self.page.settingsSections[2].rows[0];reset.action();
            check(SGRLightRead(SGRLightArtwork).mode==SGRLightNone&&SGRLightRead(SGRLightRim).mode==SGRLightUniform,@"reset only active zone");
            self.page.settingsSections[2].rows[1].action();check(!SGRLightEnabled(),@"reset all restores off");
            [report appendFormat:@"%lu/%lu passed\n",(unsigned long)pass,(unsigned long)(pass+fail)];
            [report writeToFile:[NSTemporaryDirectory() stringByAppendingPathComponent:@"verification.txt"] atomically:YES encoding:NSUTF8StringEncoding error:nil];NSLog(@"%@",report);
        });
    });
}
@end
int main(int argc,char **argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(AppDelegate.class));}}
