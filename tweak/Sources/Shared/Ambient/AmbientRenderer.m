#import "AmbientRenderer.h"
#import "Shared/AudioEffects/SGDSPEffects.h"
#import <math.h>
#import <stdatomic.h>
#import <stdlib.h>
#import <string.h>

enum { kBlock = 256 };
_Static_assert(ATOMIC_LLONG_LOCK_FREE==2 && ATOMIC_INT_LOCK_FREE==2, "Audio updates must be lock-free");
struct SGAmbientRenderState {
    SGDSPAmbient *sounds[SGDSPAmbientSoundCount];
    float volume;
    _Atomic unsigned long long desiredMix; // Six 7-bit gains, one atomic snapshot.
    _Atomic int desiredPercent;
    float weights[SGDSPAmbientSoundCount], weightStep;
    float gain, gainStep;
    bool initial;
};
static int soundIndex(int sound){return sound<0?0:sound>=SGDSPAmbientSoundCount?SGDSPAmbientSoundCount-1:sound;}
static int percentIndex(double v){return isfinite(v)?(int)lround(fmax(0,fmin(100,v))):0;}
static unsigned long long pack(const uint8_t weights[6]){
    unsigned long long n=0;for(int i=0;i<6;i++)n|=((unsigned long long)(weights[i]>100?100:weights[i]))<<(7*i);return n;
}
static float approach(float value,float target,float step){return value<target?fminf(target,value+step):fmaxf(target,value-step);}
SGAmbientRenderState *SGAmbientRenderCreate(double rate,int sound,double levelPercent){
    if(!isfinite(rate)||rate<8000||rate>192000)return NULL;
    SGAmbientRenderState *s=calloc(1,sizeof *s);if(!s)return NULL;
    s->volume=1;s->initial=true;s->weightStep=(float)(1/(rate*.075));s->gainStep=(float)(1/(rate*.035));
    atomic_init(&s->desiredMix,100ULL<<(7*soundIndex(sound)));atomic_init(&s->desiredPercent,percentIndex(levelPercent));
    for(int i=0;i<6;i++){s->sounds[i]=SGDSPAmbientCreate(rate,i,100,&s->volume);if(!s->sounds[i]){SGAmbientRenderFree(s);return NULL;}}
    return s;
}
void SGAmbientRenderFree(SGAmbientRenderState *s){if(!s)return;for(int i=0;i<6;i++)free(s->sounds[i]);free(s);}
void SGAmbientRenderSetMix(SGAmbientRenderState *s,const uint8_t weights[6],double levelPercent){
    if(!s||!weights)return;
    atomic_store_explicit(&s->desiredMix,pack(weights),memory_order_relaxed);
    atomic_store_explicit(&s->desiredPercent,percentIndex(levelPercent),memory_order_relaxed);
}
void SGAmbientRenderSelect(SGAmbientRenderState *s,int sound,double levelPercent){
    uint8_t weights[6]={0};weights[soundIndex(sound)]=100;SGAmbientRenderSetMix(s,weights,levelPercent);
}
void SGAmbientRender(SGAmbientRenderState *s,float *left,float *right,uint32_t frames){
    if(!s||!left||!right||!frames)return;
    for(uint32_t done=0;done<frames;){
        uint32_t count=frames-done<kBlock?frames-done:kBlock;
        unsigned long long packed=atomic_load_explicit(&s->desiredMix,memory_order_relaxed);
        float targets[6];for(int c=0;c<6;c++)targets[c]=(float)((packed>>(7*c))&127)/100.f;
        float gainTarget=atomic_load_explicit(&s->desiredPercent,memory_order_relaxed)/100.f;gainTarget*=gainTarget;
        if(s->initial||(gainTarget==0&&s->gain==0)){
            memcpy(s->weights,targets,sizeof targets);s->initial=false;
        }
        if(gainTarget==0&&s->gain==0){
            memset(left+done,0,count*sizeof(float));memset(right+done,0,count*sizeof(float));done+=count;continue;
        }
        float mixL[kBlock]={0},mixR[kBlock]={0},norm[kBlock]={0};
        for(int c=0;c<6;c++){
            float weight=s->weights[c],target=targets[c];
            if(weight==0&&target==0)continue; // Inactive layers consume no noise-generation CPU.
            float laneL[kBlock]={0},laneR[kBlock]={0};SGDSPAmbientRun(s->sounds[c],laneL,laneR,count);
            for(uint32_t i=0;i<count;i++){
                mixL[i]+=weight*laneL[i];mixR[i]+=weight*laneR[i];norm[i]+=weight;
                weight=approach(weight,target,s->weightStep);
            }
            s->weights[c]=weight;
        }
        for(uint32_t i=0;i<count;i++){
            // Keep aggregate headroom when layering sounds; one alone is unchanged.
            s->gain=approach(s->gain,gainTarget,s->gainStep);
            float scale=s->gain/fmaxf(1,norm[i]),l=scale*mixL[i],r=scale*mixR[i];
            left[done+i]=isfinite(l)?fmaxf(-.9f,fminf(.9f,l)):0;right[done+i]=isfinite(r)?fmaxf(-.9f,fminf(.9f,r)):0;
        }
        done+=count;
    }
}
