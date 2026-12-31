#import "AmbientStandalone.h"
#import "AmbientRenderer.h"
#import "AmbientScenes.h"
#import "Core/SGCore.h"
#import "Shared/AudioEffects/AudioEffects.h"
#import <AVFAudio/AVFAudio.h>
#import <AudioToolbox/AudioToolbox.h>
#import <UIKit/UIKit.h>

NSNotificationName const SGAmbientStandaloneDidChange=@"SGAmbientStandaloneDidChange";
static const double kRate=48000;
@interface SGAmbientSource : NSObject {
    @public SGAmbientRenderState *state;
}
@end
@implementation SGAmbientSource
- (void)dealloc { SGAmbientRenderFree(state); }
@end

@interface SGAmbientStandaloneCore : NSObject
@property(nonatomic,strong) AVAudioEngine *engine;
@property(nonatomic,strong) AVAudioSourceNode *node;
@property(nonatomic,strong) SGAmbientSource *source;
@property(nonatomic,strong) NSTimer *timer;
@property(nonatomic) NSInteger minutes;
@property(nonatomic) BOOL running;
@property(nonatomic) NSUInteger generation;
- (void)stopNow;
- (void)stopFaded;
- (void)refresh;
- (void)reschedule;
@end
@implementation SGAmbientStandaloneCore
- (instancetype)init {
    if(!(self=[super init]))return nil;
    NSNotificationCenter *c=NSNotificationCenter.defaultCenter;
    __weak typeof(self) weak=self;
    for(NSNotificationName name in @[AVAudioSessionInterruptionNotification, AVAudioSessionRouteChangeNotification, UIApplicationDidEnterBackgroundNotification, AVAudioEngineConfigurationChangeNotification, NSUserDefaultsDidChangeNotification]){
        [c addObserverForName:name object:nil queue:nil usingBlock:^(NSNotification *note){
            // Notification sources are not necessarily on main; all engine lifetime is main-only.
            dispatch_async(dispatch_get_main_queue(),^{
                SGAmbientStandaloneCore *live=weak;if(!live.engine)return;
                if([note.name isEqualToString:NSUserDefaultsDidChangeNotification]){[live refresh];return;}
                if([note.name isEqualToString:AVAudioEngineConfigurationChangeNotification] && note.object!=live.engine)return;
                if([note.name isEqualToString:AVAudioSessionInterruptionNotification] && [note.userInfo[AVAudioSessionInterruptionTypeKey] integerValue]!=AVAudioSessionInterruptionTypeBegan)return;
                if([note.name isEqualToString:AVAudioSessionRouteChangeNotification]){
                    NSInteger reason=[note.userInfo[AVAudioSessionRouteChangeReasonKey] integerValue];
                    if(reason!=AVAudioSessionRouteChangeReasonOldDeviceUnavailable && reason!=AVAudioSessionRouteChangeReasonNoSuitableRouteForCategory)return;
                }
                [live stopNow]; // No automatic restart after losing the route, background or interruption.
            });
        }];
    }
    return self;
}
- (void)reschedule {
    [self.timer invalidate];self.timer=nil;
    if(!self.running||self.minutes<=0)return;
    __weak typeof(self) weak=self;
    NSTimeInterval duration=self.minutes*60;
    self.timer=[NSTimer scheduledTimerWithTimeInterval:duration repeats:NO block:^(__unused NSTimer *timer){[weak stopFaded];}];
    self.timer.tolerance=1;
}
- (void)stopNow {
    ++self.generation;
    BOOL had=self.engine!=nil;
    self.running=NO;[self.timer invalidate];self.timer=nil;
    [self.engine stop];
    if(self.node)[self.engine detachNode:self.node];
    self.node=nil;self.engine=nil;self.source=nil;
    if(had)[NSNotificationCenter.defaultCenter postNotificationName:SGAmbientStandaloneDidChange object:nil];
}
- (void)stopFaded {
    if(!self.engine || !self.running)return;
    self.running=NO;[self.timer invalidate];self.timer=nil;
    uint8_t weights[6];SGAmbientSceneWeights(weights);SGAmbientRenderSetMix(self.source->state,weights,0);
    NSUInteger ticket=++self.generation;
    [NSNotificationCenter.defaultCenter postNotificationName:SGAmbientStandaloneDidChange object:nil];
    __weak typeof(self) weak=self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(.09*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
        if(weak.generation==ticket)[weak stopNow];
    });
}
- (void)refresh {
    if(!self.running || !self.source)return;
    // The existing music-mix setting remains authoritative; never create a second ambient layer.
    if(SGDSPSwitch(SGKeyDSP) && SGDSPSwitch(SGKeyDSPAmbient)){[self stopNow];return;}
    uint8_t weights[6];SGAmbientSceneWeights(weights);SGAmbientRenderSetMix(self.source->state,weights,SGDSPNumber(SGKeyDSPAmbientLevel));
}
@end

static SGAmbientStandaloneCore *core(void) {
    static SGAmbientStandaloneCore *value; static dispatch_once_t once;
    dispatch_once(&once,^{value=[SGAmbientStandaloneCore new];});return value;
}
BOOL SGAmbientStandaloneRunning(void){return core().running;}
static NSError *errorWith(NSString *message){
    return [NSError errorWithDomain:@"Vitrine.Ambient" code:1 userInfo:@{NSLocalizedDescriptionKey:SGL(message)}];
}
BOOL SGAmbientStandaloneStart(NSError **error){
    NSCAssert(NSThread.isMainThread,@"Ambient lifecycle runs on main");
    SGAmbientStandaloneCore *c=core();
    if(c.running)return YES;
    if(SGDSPSwitch(SGKeyDSP)&&SGDSPSwitch(SGKeyDSPAmbient)){
        if(error)*error=errorWith(@"Turn off ambient mixing before starting standalone sound.");return NO;
    }
    // A user may restart during the brief fade. Finish the earlier engine before allocating a new one.
    if(c.engine)[c stopNow];
    SGAmbientSource *source=[SGAmbientSource new];
    source->state=SGAmbientRenderCreate(kRate,(int)SGDSPNumber(SGKeyDSPAmbientSound),SGDSPNumber(SGKeyDSPAmbientLevel));
    if(!source->state){if(error)*error=errorWith(@"Could not start ambient sound.");return NO;}
    uint8_t weights[6];SGAmbientSceneWeights(weights);SGAmbientRenderSetMix(source->state,weights,SGDSPNumber(SGKeyDSPAmbientLevel));
    AVAudioFormat *format=[[AVAudioFormat alloc]initStandardFormatWithSampleRate:kRate channels:2];
    AVAudioEngine *engine=[AVAudioEngine new];
    AVAudioSourceNode *node=[[AVAudioSourceNode alloc]initWithFormat:format renderBlock:^OSStatus(BOOL *silence,const AudioTimeStamp *timestamp,AVAudioFrameCount frames,AudioBufferList *output){
        // Captured source owns its preallocated state until the callback is released.
        if(output->mNumberBuffers!=2 || output->mBuffers[0].mNumberChannels!=1 || output->mBuffers[1].mNumberChannels!=1 ||
           output->mBuffers[0].mDataByteSize<frames*sizeof(float) || output->mBuffers[1].mDataByteSize<frames*sizeof(float) ||
           !output->mBuffers[0].mData || !output->mBuffers[1].mData){
            for(UInt32 i=0;i<output->mNumberBuffers;i++)if(output->mBuffers[i].mData)memset(output->mBuffers[i].mData,0,output->mBuffers[i].mDataByteSize);
            *silence=YES;return noErr;
        }
        SGAmbientRender(source->state,output->mBuffers[0].mData,output->mBuffers[1].mData,frames);*silence=NO;return noErr;
    }];
    [engine attachNode:node];[engine connect:node to:engine.mainMixerNode format:format];
    NSError *failure=nil;
#if SG_AMBIENT_HARNESS
    if(![engine enableManualRenderingMode:AVAudioEngineManualRenderingModeOffline format:format maximumFrameCount:4096 error:&failure]){
        if(error)*error=failure;return NO;
    }
#endif
    // Do not call setCategory/setActive, touch the host's session, or ask for background entitlements.
    [engine prepare];
    if(![engine startAndReturnError:&failure]){
        [engine stop];if(error)*error=failure?:errorWith(@"Could not start ambient sound.");return NO;
    }
    c.engine=engine;c.node=node;c.source=source;c.running=YES;c.generation++;
    [c reschedule];[NSNotificationCenter.defaultCenter postNotificationName:SGAmbientStandaloneDidChange object:nil];return YES;
}
void SGAmbientStandaloneStop(void){[core() stopFaded];}
void SGAmbientStandaloneRefresh(void){[core() refresh];}
NSInteger SGAmbientStandaloneTimerMinutes(void){return core().minutes;}
void SGAmbientStandaloneSetTimerMinutes(NSInteger minutes){
    SGAmbientStandaloneCore *c=core();c.minutes=MAX(0,MIN(120,minutes));[c reschedule];
}
#if SG_AMBIENT_HARNESS
void SGAmbientStandaloneFireTimerTest(void){[core().timer fire];}
BOOL SGAmbientStandaloneRenderTest(float *left,float *right,uint32_t frames){
    SGAmbientStandaloneCore *c=core();if(!c.engine||!left||!right||!frames||frames>4096)return NO;
    AVAudioPCMBuffer *buffer=[[AVAudioPCMBuffer alloc]initWithPCMFormat:c.engine.manualRenderingFormat frameCapacity:frames];
    NSError *error=nil;AVAudioEngineManualRenderingStatus result=[c.engine renderOffline:frames toBuffer:buffer error:&error];
    if(result!=AVAudioEngineManualRenderingStatusSuccess||buffer.frameLength!=frames||!buffer.floatChannelData)return NO;
    memcpy(left,buffer.floatChannelData[0],frames*sizeof(float));memcpy(right,buffer.floatChannelData[1],frames*sizeof(float));return YES;
}
#endif
