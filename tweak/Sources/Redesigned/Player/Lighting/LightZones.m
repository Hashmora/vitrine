#import "LightZones.h"
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import <stdatomic.h>
NSNotificationName const SGRLightZonesChanged=@"SGRLightZonesChanged";
static NSString *key(SGRLightZone zone){
    return @[@"spotifyglass.redesign.player.lightZones.edge",@"spotifyglass.redesign.player.lightZones.rim",
             @"spotifyglass.redesign.player.lightZones.artwork",@"spotifyglass.redesign.player.lightZones.controls"][(NSUInteger)zone];
}
static BOOL valid(SGRLightZone zone){return zone>=0&&zone<SGRLightZoneCount;}
static SGRLightSpec defaults(SGRLightZone zone){
    switch(zone){
        case SGRLightEdge:return (SGRLightSpec){SGRLightUniform,0x6B90F5,25,48,50,NO};
        case SGRLightRim:return (SGRLightSpec){SGRLightFromArtwork,0xBF7BBF,35,45,50,NO};
        case SGRLightArtwork:return (SGRLightSpec){SGRLightNone,0xA968E0,28,65,50,NO};
        default:return (SGRLightSpec){SGRLightNone,0x6FD3C7,20,45,50,NO};
    }
}
static NSInteger percent(NSInteger n){return MAX(0,MIN(100,n));}
static uint64_t pack(SGRLightSpec s){
    NSInteger mode=s.mode<0||s.mode>SGRLightFromArtwork?SGRLightNone:s.mode;
    return (uint64_t)mode|((uint64_t)percent(s.intensity)<<2)|((uint64_t)percent(s.spread)<<9)|
        (((uint64_t)s.rgb&0xffffff)<<16)|((uint64_t)(s.pulse?1:0)<<40)|((uint64_t)percent(s.speed)<<41);
}
NSArray<NSString *> *SGRLightZoneNames(void){return @[@"Edge light",@"Rim light",@"Artwork",@"Controls"];}
BOOL SGRLightEnabled(void){return SGFlag(SGRKeyLightZones,NO);}
SGRLightSpec SGRLightRead(SGRLightZone zone){
    if(!valid(zone))return defaults(SGRLightEdge);
    NSInteger n=SGInt(key(zone),(NSInteger)pack(defaults(zone)));
    if(n<0||((uint64_t)n>>48)!=0)return defaults(zone);
    uint64_t m=(uint64_t)n;SGRLightMode mode=(SGRLightMode)(m&3);
    return (SGRLightSpec){mode>SGRLightFromArtwork?SGRLightNone:mode,(NSInteger)((m>>16)&0xffffff),
        percent((m>>2)&127),percent((m>>9)&127),percent((m>>41)&127),(BOOL)((m>>40)&1)};
}
static _Atomic uint64_t revision=1;
uint64_t SGRLightRevision(void){
    static dispatch_once_t once;
    dispatch_once(&once,^{SGObservePrefs(^{atomic_fetch_add_explicit(&revision,1,memory_order_relaxed);});});
    return atomic_load_explicit(&revision,memory_order_relaxed);
}
void SGRLightNotify(void){atomic_fetch_add_explicit(&revision,1,memory_order_relaxed);[NSNotificationCenter.defaultCenter postNotificationName:SGRLightZonesChanged object:nil];}
void SGRLightWrite(SGRLightZone zone,SGRLightSpec spec){if(valid(zone)){SGSetInt(key(zone),(NSInteger)pack(spec));SGRLightNotify();}}
void SGRLightResetZone(SGRLightZone zone){if(valid(zone))SGRLightWrite(zone,defaults(zone));}
void SGRLightResetAll(void){for(int i=0;i<SGRLightZoneCount;i++)[NSUserDefaults.standardUserDefaults removeObjectForKey:key(i)];SGSetEnabled(SGRKeyLightZones,NO);SGPrefsChanged();SGRLightNotify();}
NSString *SGRLightSummary(void){return SGRLightEnabled()?@"On":@"Off";}

#pragma mark - original lightweight decoration

@implementation SGRLightDecoration {
    CAShapeLayer *_edge,*_rim;
    CAGradientLayer *_artwork,*_controls;
    BOOL _cached,_lastEnabled,_lastMotion;CGRect _lastBounds,_lastArt,_lastControls;
    uint64_t _lastSpecs[4];UIColor *_lastPalette;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if(!(self=[super initWithFrame:frame]))return nil;
    self.userInteractionEnabled=NO;self.accessibilityElementsHidden=YES;self.clipsToBounds=YES;
    _edge=[CAShapeLayer layer];_rim=[CAShapeLayer layer];
    for(CAShapeLayer *line in @[_edge,_rim]){line.fillColor=nil;line.lineCap=kCALineCapRound;[self.layer addSublayer:line];}
    _artwork=[CAGradientLayer layer];_controls=[CAGradientLayer layer];
    for(CAGradientLayer *field in @[_artwork,_controls]){
        field.type=kCAGradientLayerRadial;field.startPoint=CGPointMake(.5,.5);field.endPoint=CGPointMake(1,1);
        field.locations=@[@0,@.4,@1];[self.layer insertSublayer:field atIndex:0];
    }
    for(NSNotificationName name in @[UIAccessibilityReduceMotionStatusDidChangeNotification,UIApplicationDidBecomeActiveNotification,UIApplicationDidEnterBackgroundNotification])
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(reload) name:name object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(powerChanged) name:NSProcessInfoPowerStateDidChangeNotification object:nil];
    return self;
}
- (void)powerChanged {__weak typeof(self) weak=self;dispatch_async(dispatch_get_main_queue(),^{[weak reload];});}
- (void)dealloc{[NSNotificationCenter.defaultCenter removeObserver:self];}
- (void)setArtworkRect:(CGRect)r{if(!CGRectEqualToRect(_artworkRect,r)){_artworkRect=r;[self setNeedsLayout];}}
- (void)setControlsRect:(CGRect)r{if(!CGRectEqualToRect(_controlsRect,r)){_controlsRect=r;[self setNeedsLayout];}}
- (void)setArtworkColor:(UIColor *)c{if(_artworkColor!=c&&![_artworkColor isEqual:c]){_artworkColor=c;[self reload];}}
- (void)setMotionAllowed:(BOOL)allowed{if(_motionAllowed==allowed)return;_motionAllowed=allowed;[self reload];}
- (UIColor *)colorFor:(SGRLightSpec)s{return s.mode==SGRLightFromArtwork&&self.artworkColor?self.artworkColor:SGColorRGB(s.rgb);}
- (void)pulse:(CALayer *)layer spec:(SGRLightSpec)s active:(BOOL)active {
    BOOL animate=active&&s.pulse&&self.motionAllowed&&self.window&&UIApplication.sharedApplication.applicationState==UIApplicationStateActive&&!UIAccessibilityIsReduceMotionEnabled()&&!NSProcessInfo.processInfo.lowPowerModeEnabled;
    if(!animate){if([layer animationForKey:@"lightPulse"])[layer removeAnimationForKey:@"lightPulse"];return;}
    CFTimeInterval duration=2.2-1.6*s.speed/100.0;
    CAAnimation *old=[layer animationForKey:@"lightPulse"];if(old&&fabs(old.duration-duration)<.001)return;
    CABasicAnimation *motion=[CABasicAnimation animationWithKeyPath:@"opacity"];motion.fromValue=@0.6;motion.toValue=@1;
    motion.duration=duration;motion.autoreverses=YES;motion.repeatCount=HUGE_VALF;motion.timingFunction=[CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    [layer addAnimation:motion forKey:@"lightPulse"];
}
- (void)line:(CAShapeLayer *)line zone:(SGRLightZone)zone rect:(CGRect)rect radius:(CGFloat)radius {
    SGRLightSpec s=SGRLightRead(zone);BOOL active=SGRLightEnabled()&&s.mode!=SGRLightNone&&s.intensity>0&&!CGRectIsEmpty(rect);
    line.hidden=!active;line.frame=self.bounds;
    if(active){
        UIColor *color=[self colorFor:s];CGFloat spread=s.spread/100.0,amount=s.intensity/100.0;
        line.path=[UIBezierPath bezierPathWithRoundedRect:rect cornerRadius:radius].CGPath;
        line.strokeColor=[color colorWithAlphaComponent:.15+.65*amount].CGColor;
        line.lineWidth=1+3.5*spread;line.shadowColor=color.CGColor;line.shadowOpacity=(float)(.65*amount);
        line.shadowOffset=CGSizeZero;line.shadowRadius=2+15*spread;
        CGPathRef outline=CGPathCreateCopyByStrokingPath(line.path,NULL,line.lineWidth,kCGLineCapRound,kCGLineJoinRound,2);line.shadowPath=outline;CGPathRelease(outline);
    }
    [self pulse:line spec:s active:active];
}
- (void)field:(CAGradientLayer *)field zone:(SGRLightZone)zone rect:(CGRect)rect {
    SGRLightSpec s=SGRLightRead(zone);BOOL active=SGRLightEnabled()&&s.mode!=SGRLightNone&&s.intensity>0&&!CGRectIsEmpty(rect);
    field.hidden=!active;
    if(active){
        CGFloat expand=8+(.3*MAX(rect.size.width,rect.size.height))*s.spread/100.0;
        field.frame=CGRectInset(rect,-expand,-expand);
        CGFloat opacity=(zone==SGRLightControls?.20:.48)*s.intensity/100.0;
        UIColor *color=[self colorFor:s];field.colors=@[(id)[color colorWithAlphaComponent:opacity].CGColor,
            (id)[color colorWithAlphaComponent:opacity*.42].CGColor,(id)[color colorWithAlphaComponent:0].CGColor];
    }
    [self pulse:field spec:s active:active];
}
- (void)reload {
    uint64_t specs[4];for(int i=0;i<4;i++)specs[i]=pack(SGRLightRead(i));
    BOOL enabled=SGRLightEnabled(),motion=self.motionAllowed&&self.window&&UIApplication.sharedApplication.applicationState==UIApplicationStateActive&&!UIAccessibilityIsReduceMotionEnabled()&&!NSProcessInfo.processInfo.lowPowerModeEnabled;
    if(_cached&&_lastEnabled==enabled&&_lastMotion==motion&&CGRectEqualToRect(_lastBounds,self.bounds)&&CGRectEqualToRect(_lastArt,self.artworkRect)&&CGRectEqualToRect(_lastControls,self.controlsRect)&&memcmp(specs,_lastSpecs,sizeof specs)==0&&(_lastPalette==self.artworkColor||[_lastPalette isEqual:self.artworkColor]))return;
    _cached=YES;_lastEnabled=enabled;_lastMotion=motion;_lastBounds=self.bounds;_lastArt=self.artworkRect;_lastControls=self.controlsRect;memcpy(_lastSpecs,specs,sizeof specs);_lastPalette=self.artworkColor;
    [CATransaction begin];[CATransaction setDisableActions:YES];
    CGRect edge=CGRectInset(self.bounds,3,3);
    [self field:_artwork zone:SGRLightArtwork rect:self.artworkRect];
    [self field:_controls zone:SGRLightControls rect:self.controlsRect];
    [self line:_edge zone:SGRLightEdge rect:edge radius:MIN(26,edge.size.width/5)];
    CGRect art=CGRectIsEmpty(self.artworkRect)?CGRectZero:CGRectInset(self.artworkRect,-2,-2);
    [self line:_rim zone:SGRLightRim rect:art radius:MIN(14,art.size.width/6)];
    [CATransaction commit];
}
- (void)layoutSubviews{[super layoutSubviews];[self reload];}
- (void)didMoveToWindow{[super didMoveToWindow];[self reload];}
@end
