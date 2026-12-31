#import <Foundation/Foundation.h>
// Foreground-only standalone original noise. Normal AVAudioEngine; it never
// changes the host's audio session category, playback state or permissions.
extern NSNotificationName const SGAmbientStandaloneDidChange;
BOOL SGAmbientStandaloneRunning(void);
BOOL SGAmbientStandaloneStart(NSError **error);
void SGAmbientStandaloneStop(void);
void SGAmbientStandaloneRefresh(void);
NSInteger SGAmbientStandaloneTimerMinutes(void);
void SGAmbientStandaloneSetTimerMinutes(NSInteger minutes);
#if SG_AMBIENT_HARNESS
// The same source node in AVAudioEngine manual-render mode, no speaker output.
BOOL SGAmbientStandaloneRenderTest(float *left,float *right,uint32_t frames);
void SGAmbientStandaloneFireTimerTest(void);
#endif
