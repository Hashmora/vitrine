#import "AmbientRenderer.h"
#import "Shared/AudioEffects/SGDSPEffects.h"
#import <math.h>
#import <stdatomic.h>
#import <stdlib.h>
#import <string.h>

enum { kBlock = 256 };
_Static_assert(ATOMIC_INT_LOCK_FREE==2, "Audio updates must be lock-free");
struct SGAmbientRenderState {
    SGDSPAmbient *sounds[SGDSPAmbientSoundCount];
    float volume;
    _Atomic int desiredSound, desiredPercent;
    int current, previous;
    uint32_t crossfadeFrames, crossfadeLeft;
    float gain, gainStep;
};
static int soundIndex(int sound) { return sound < 0 ? 0 : sound >= SGDSPAmbientSoundCount ? SGDSPAmbientSoundCount-1 : sound; }
static int percentIndex(double level) { return isfinite(level) ? (int)lround(fmax(0,fmin(100,level))) : 0; }

SGAmbientRenderState *SGAmbientRenderCreate(double rate, int sound, double levelPercent) {
    if (!isfinite(rate) || rate < 8000 || rate > 192000) return NULL;
    SGAmbientRenderState *s=calloc(1,sizeof *s); if (!s) return NULL;
    s->volume=1; s->current=soundIndex(sound); s->previous=-1;
    s->crossfadeFrames=(uint32_t)ceil(rate*0.075); s->gainStep=(float)(1/(rate*.035));
    atomic_init(&s->desiredSound,s->current);atomic_init(&s->desiredPercent,percentIndex(levelPercent));
    for (int i=0;i<SGDSPAmbientSoundCount;i++) {
        s->sounds[i]=SGDSPAmbientCreate(rate,i,100,&s->volume);
        if (!s->sounds[i]) { SGAmbientRenderFree(s);return NULL; }
    }
    return s;
}
void SGAmbientRenderFree(SGAmbientRenderState *s) {
    if(!s)return;for(int i=0;i<SGDSPAmbientSoundCount;i++)free(s->sounds[i]);free(s);
}
void SGAmbientRenderSelect(SGAmbientRenderState *s,int sound,double levelPercent) {
    if(!s)return;
    atomic_store_explicit(&s->desiredSound,soundIndex(sound),memory_order_relaxed);
    atomic_store_explicit(&s->desiredPercent,percentIndex(levelPercent),memory_order_relaxed);
}
void SGAmbientRender(SGAmbientRenderState *s,float *left,float *right,uint32_t frames) {
    if(!s||!left||!right||!frames)return;
    for(uint32_t done=0;done<frames;){
        uint32_t count=frames-done<kBlock?frames-done:kBlock;
        int next=atomic_load_explicit(&s->desiredSound,memory_order_relaxed);
        float target=atomic_load_explicit(&s->desiredPercent,memory_order_relaxed)/100.f;
        target*=target;
        if(target==0 && s->gain==0){
            s->current=next;s->previous=-1;s->crossfadeLeft=0;
            memset(left+done,0,count*sizeof(float));memset(right+done,0,count*sizeof(float));done+=count;continue;
        }
        if(next!=s->current && s->previous<0){
            s->previous=s->current;s->current=next;s->crossfadeLeft=s->crossfadeFrames;
        }
        float nowL[kBlock]={0},nowR[kBlock]={0},oldL[kBlock]={0},oldR[kBlock]={0};
        SGDSPAmbientRun(s->sounds[s->current],nowL,nowR,count);
        if(s->previous>=0)SGDSPAmbientRun(s->sounds[s->previous],oldL,oldR,count);
        for(uint32_t i=0;i<count;i++){
            // A second queued selection waits for the current 75ms fade to finish.
            float f=s->crossfadeLeft?1.f-(float)s->crossfadeLeft/s->crossfadeFrames:1.f;
            if(s->crossfadeLeft && !--s->crossfadeLeft)s->previous=-1;
            if(s->gain<target)s->gain=fminf(target,s->gain+s->gainStep);
            else if(s->gain>target)s->gain=fmaxf(target,s->gain-s->gainStep);
            float l=s->gain*(nowL[i]*f+oldL[i]*(1-f)), r=s->gain*(nowR[i]*f+oldR[i]*(1-f));
            left[done+i]=isfinite(l)?fmaxf(-.9f,fminf(.9f,l)):0;
            right[done+i]=isfinite(r)?fmaxf(-.9f,fminf(.9f,r)):0;
        }
        done+=count;
    }
}
