#import "LightZones.h"
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import <objc/runtime.h>
#import <math.h>

static char kLighting;
@interface SGRRuntimeLight : NSObject
@property(nonatomic,strong)SGRLightDecoration *view;
@property(nonatomic)uint64_t revision;
@end
@implementation SGRRuntimeLight
@end
static BOOL usable(CGRect r){return !CGRectIsNull(r)&&!CGRectIsInfinite(r)&&!CGRectIsEmpty(r)&&isfinite(r.origin.x)&&isfinite(r.origin.y)&&isfinite(r.size.width)&&isfinite(r.size.height);}

CGRect SGRLightViewportIn(UIView *field){
    UIWindow *window=field.window;if(!window)return CGRectNull;
    CGRect viewport=CGRectIntersection(field.bounds,[field convertRect:window.bounds fromView:window]);
    for(UIView *v=field;v;v=v.superview){
        if(v.hidden||v.alpha<.01)return CGRectNull;
        if(v.clipsToBounds&&v!=field)viewport=CGRectIntersection(viewport,[field convertRect:v.bounds fromView:v]);
        if(!usable(viewport))return CGRectNull;
        if(v==window)break;
    }
    return viewport;
}
UIColor *SGRLightTintForFieldColor(UIColor *color,BOOL coverAvailable){
    // A cached color from the already-rendered field; no palette allocation on unchanged layout passes.
    static UIColor *lastColor,*lastTint;static BOOL known,lastAvailable;
    if(known&&lastAvailable==coverAvailable&&(lastColor==color||[lastColor isEqual:color]))return lastTint;
    known=YES;lastAvailable=coverAvailable;lastColor=color;lastTint=nil;
    CGFloat h=0,s=0,v=0,a=0;
    if(!coverAvailable||![color getHue:&h saturation:&s brightness:&v alpha:&a]||s<.04||v<.04)return nil;
    // The existing field's palette is darkened for its text. Lift only brightness,
    // preserving its hue and saturation, with no second artwork read or bitmap.
    v=MAX(.58,v);CGFloat c=v*s,x=c*(1-fabs(fmod(h*6,2)-1)),m=v-c,r=0,g=0,b=0;
    switch((NSInteger)floor(h*6)%6){case 0:r=c;g=x;break;case 1:r=x;g=c;break;case 2:g=c;b=x;break;case 3:g=x;b=c;break;case 4:r=x;b=c;break;default:r=c;b=x;break;}
    lastTint=SGColorRGB((lround((r+m)*255)<<16)|(lround((g+m)*255)<<8)|lround((b+m)*255));return lastTint;
}
void SGRLightRemove(UIView *field){
    if(!field)return;
    SGRRuntimeLight *state=objc_getAssociatedObject(field,&kLighting);
    if(state){state.view.motionAllowed=NO;[state.view removeFromSuperview];objc_setAssociatedObject(field,&kLighting,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);}
}
static CGRect within(CGRect rect,CGRect viewport){
    if(!usable(rect))return CGRectZero;
    CGRect seen=CGRectIntersection(rect,viewport);if(!usable(seen)||seen.size.width*seen.size.height<rect.size.width*rect.size.height*.5)return CGRectZero;
    return CGRectOffset(seen,-CGRectGetMinX(viewport),-CGRectGetMinY(viewport));
}
void SGRLightApply(UIView *field,CGRect viewport,CGRect artwork,CGRect controls,UIColor *palette,BOOL visible,BOOL motionAllowed){
    if(!field)return;
    viewport=CGRectIntersection(viewport,field.bounds);
    // Zero new views, animations or artwork work when the feature is not in use.
    if(!SGRLightEnabled()||!visible||!field.window||!usable(viewport)||viewport.size.width<80||viewport.size.height<80){
        SGRLightRemove(field);return;
    }
    SGRRuntimeLight *state=objc_getAssociatedObject(field,&kLighting);
    CGRect art=within(artwork,viewport),buttons=within(controls,viewport);
    uint64_t revision=SGRLightRevision();
    SGRLightDecoration *view=state.view;
    if(view&&state.revision==revision&&CGRectEqualToRect(view.frame,viewport)&&CGRectEqualToRect(view.artworkRect,art)&&CGRectEqualToRect(view.controlsRect,buttons)&&
       (view.artworkColor==palette||[view.artworkColor isEqual:palette])&&view.motionAllowed==motionAllowed&&field.subviews.lastObject==view)return;
    if(!view){state=[SGRRuntimeLight new];view=[[SGRLightDecoration alloc]initWithFrame:viewport];state.view=view;view.accessibilityIdentifier=@"runtime-light-decoration";objc_setAssociatedObject(field,&kLighting,state,OBJC_ASSOCIATION_RETAIN_NONATOMIC);[field addSubview:view];}
    state.revision=revision;
    if(!CGRectEqualToRect(view.frame,viewport))view.frame=viewport;
    view.artworkRect=art;view.controlsRect=buttons;view.artworkColor=palette;view.motionAllowed=motionAllowed;
    if(field.subviews.lastObject!=view)[field bringSubviewToFront:view];
    [view reload];
}
