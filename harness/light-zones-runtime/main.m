#import <UIKit/UIKit.h>
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Redesigned/Player/Lighting/LightZones.h"
static NSUInteger pass,fail;static NSMutableString *report;
static void check(BOOL condition,NSString *name){[report appendFormat:@"%@ %@\n",condition?@"PASS":@"FAIL",name];if(condition)pass++;else fail++;}
@interface AppDelegate:UIResponder<UIApplicationDelegate>
@property(nonatomic,strong) UIWindow *window;
@property(nonatomic,strong) UIViewController *root;
@property(nonatomic,strong) UIView *field,*art;
@property(nonatomic,strong) UIButton *play;
@property(nonatomic,strong) UILabel *title,*artist;
@end
@implementation AppDelegate
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
    SGRLightResetAll();self.window=[[UIWindow alloc]initWithFrame:UIScreen.mainScreen.bounds];self.window.overrideUserInterfaceStyle=UIUserInterfaceStyleDark;
    self.root=[UIViewController new];self.root.view.backgroundColor=UIColor.blackColor;
    self.field=[UIView new];self.field.backgroundColor=SGColorRGB(0x151A29);[self.root.view addSubview:self.field];
    self.art=[UIView new];self.art.backgroundColor=SGColorRGB(0x536F9C);self.art.layer.cornerRadius=14;[self.root.view addSubview:self.art];
    UIImageView *symbol=[[UIImageView alloc]initWithImage:[UIImage systemImageNamed:@"music.note" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:64 weight:UIImageSymbolWeightMedium]]];symbol.tintColor=UIColor.whiteColor;symbol.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;symbol.contentMode=UIViewContentModeCenter;[self.art addSubview:symbol];
    self.title=[UILabel new];self.title.text=@"Paper Lanterns";self.title.font=[UIFont systemFontOfSize:24 weight:UIFontWeightBold];self.title.textColor=UIColor.whiteColor;[self.root.view addSubview:self.title];
    self.artist=[UILabel new];self.artist.text=@"The Quiet Harbor";self.artist.font=[UIFont systemFontOfSize:16];self.artist.textColor=UIColor.lightGrayColor;[self.root.view addSubview:self.artist];
    self.play=[UIButton buttonWithType:UIButtonTypeSystem];[self.play setImage:[UIImage systemImageNamed:@"pause.circle.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:52 weight:UIImageSymbolWeightMedium]] forState:UIControlStateNormal];self.play.tintColor=UIColor.whiteColor;[self.root.view addSubview:self.play];
    self.window.rootViewController=self.root;[self.window makeKeyAndVisible];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),dispatch_get_main_queue(),^{[self layoutScene];symbol.frame=self.art.bounds;if([NSProcessInfo.processInfo.arguments containsObject:@"demo"])[self demo];else [self tests];});return YES;
}
- (void)layoutScene{
    CGRect b=self.root.view.bounds;CGFloat w=b.size.width,h=b.size.height,side=fmin(w-64,h*.42);
    self.field.frame=b;self.art.frame=CGRectMake((w-side)/2,h*.14,side,side);
    self.title.frame=CGRectMake(32,CGRectGetMaxY(self.art.frame)+24,w-64,35);
    self.artist.frame=CGRectMake(32,CGRectGetMaxY(self.title.frame),w-64,25);
    self.play.frame=CGRectMake((w-64)/2,h*.76,64,64);
}
- (SGRLightDecoration *)decoration{return (id)SGFirstView(self.field,^BOOL(UIView*v){return[v isKindOfClass:SGRLightDecoration.class];});}
- (void)apply:(BOOL)visible motion:(BOOL)motion {
    CGRect art=[self.field convertRect:self.art.bounds fromView:self.art],play=[self.field convertRect:self.play.bounds fromView:self.play];
    SGRLightApply(self.field,SGRLightViewportIn(self.field),art,CGRectInset(play,-60,-5),SGRLightTintForFieldColor(SGColorRGB(0x385787),YES),visible,motion);
}
- (void)allZones {
    SGSetEnabled(SGRKeyLightZones,YES);SGRLightNotify();
    for(int i=0;i<4;i++){SGRLightSpec s=SGRLightRead(i);s.mode=i==1?SGRLightFromArtwork:SGRLightUniform;s.intensity=80;s.spread=75;s.pulse=i==0;s.speed=60;SGRLightWrite(i,s);}
}
- (void)demo {
    [self apply:YES motion:YES];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(1*NSEC_PER_SEC)),dispatch_get_main_queue(),^{[self allZones];[self apply:YES motion:YES];});
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(3*NSEC_PER_SEC)),dispatch_get_main_queue(),^{SGRLightSpec s=SGRLightRead(0);s.rgb=0xEAA3B5;SGRLightWrite(0,s);[self apply:YES motion:YES];});
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(5*NSEC_PER_SEC)),dispatch_get_main_queue(),^{[self apply:YES motion:NO];});
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(6.7*NSEC_PER_SEC)),dispatch_get_main_queue(),^{[self apply:NO motion:NO];});
}
- (void)tests {
    report=[NSMutableString string];[self apply:YES motion:YES];check(![self decoration],@"master off allocates no decoration");
    check(SGRLightTintForFieldColor(SGColorRGB(0x123456),NO)==nil,@"absent artwork uses selected-color fallback");
    UIColor *palette=SGRLightTintForFieldColor(SGColorRGB(0x224466),YES);check(palette!=nil,@"palette lifted without image read");
    check(palette==SGRLightTintForFieldColor(SGColorRGB(0x224466),YES),@"palette cache reuses object");
    [self allZones];[self apply:YES motion:YES];
    SGRLightDecoration *view=[self decoration];check(view!=nil&&self.field.subviews.lastObject==view,@"actual decoration installed in background only");
    check(!view.userInteractionEnabled&&view.accessibilityElementsHidden,@"ornament neither captures touches nor accessibility");
    check([self.root.view hitTest:self.play.center withEvent:nil]==self.play,@"player control remains hit target");
    check(CGRectEqualToRect(view.frame,SGRLightViewportIn(self.field)),@"viewport matched");
    check(fabs(view.artworkRect.size.width-self.art.frame.size.width)<.1,@"real art geometry matched");
    check(view.layer.sublayers.count==4,@"four layer instances");
    for(CALayer*l in view.layer.sublayers)check(!l.hidden,@"all layers visible");
    CAShapeLayer *edge=(id)view.layer.sublayers[2];CGPathRef path=edge.path;CFTimeInterval start=CACurrentMediaTime();
    for(int i=0;i<2000;i++)[self apply:YES motion:YES];
    double elapsed=CACurrentMediaTime()-start;[report appendFormat:@"INFO 2000 cached layout calls %.4f s (source fixture CPU, not host GPU)\n",elapsed];
    check(edge.path==path&&[self decoration]==view,@"cached layout reuses paths and view");
    CGColorRef before=CGColorRetain(edge.strokeColor);
    SGRLightSpec spec=SGRLightRead(SGRLightEdge);spec.rgb=0xEE99AA;SGRLightWrite(SGRLightEdge,spec);[self apply:YES motion:YES];
    check(edge.path!=NULL&&!CGColorEqualToColor(edge.strokeColor,before),@"changed setting refreshes cached runtime");CGColorRelease(before);
    [self apply:YES motion:NO];BOOL noAnimation=YES;for(CALayer*l in view.layer.sublayers)noAnimation&=l.animationKeys.count==0;check(noAnimation,@"pause/static disables motion");
    CGRect viewport=CGRectMake(0,0,320,500);
    SGRLightApply(self.field,viewport,CGRectMake(20,-220,250,250),CGRectNull,palette,YES,NO);
    check(CGRectIsEmpty(view.artworkRect)&&CGRectIsEmpty(view.controlsRect),@"mostly clipped or missing geometry hides zones");
    CGRect saved=self.field.frame;self.field.frame=CGRectMake(0,0,840,400);
    SGRLightApply(self.field,CGRectMake(0,0,840,400),CGRectMake(25,40,220,220),CGRectMake(500,280,230,60),palette,YES,NO);
    check(CGRectEqualToRect(view.artworkRect,CGRectMake(25,40,220,220)),@"wide layout coordinates");
    check(CGRectEqualToRect(view.controlsRect,CGRectMake(500,280,230,60)),@"wide controls separate");
    self.field.frame=saved;[self apply:NO motion:NO];check(![self decoration],@"covered player removes decoration");
    [self apply:YES motion:YES];self.field.hidden=YES;check(CGRectIsNull(SGRLightViewportIn(self.field)),@"hidden field no viewport");
    [self apply:YES motion:YES];check(![self decoration],@"hidden viewport no layer");self.field.hidden=NO;
    [self apply:YES motion:NO];SGSetEnabled(SGRKeyLightZones,NO);SGRLightNotify();[self apply:YES motion:YES];check(![self decoration],@"switch off removes decoration");
    [report appendFormat:@"%lu/%lu passed\n",(unsigned long)pass,(unsigned long)(pass+fail)];
    [report writeToFile:[NSTemporaryDirectory() stringByAppendingPathComponent:@"verification.txt"] atomically:YES encoding:NSUTF8StringEncoding error:nil];NSLog(@"%@",report);
}
@end
int main(int argc,char **argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(AppDelegate.class));}}
