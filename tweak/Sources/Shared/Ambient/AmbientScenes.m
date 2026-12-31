#import "AmbientScenes.h"
#import "Core/SGCore.h"
#import "Shared/AudioEffects/AudioEffects.h"
#import <string.h>
#import <math.h>
NSArray<NSString *> *SGAmbientSceneNames(void){return @[@"Single sound",@"Rain window",@"Coast",@"Focus",@"Custom"];}
SGAmbientScene SGAmbientSceneNow(void){NSInteger n=SGInt(SGKeyAmbientScene,0);return n<0||n>SGAmbientCustom?SGAmbientSingle:(SGAmbientScene)n;}
void SGAmbientSetScene(SGAmbientScene scene){SGSetInt(SGKeyAmbientScene,scene<0||scene>SGAmbientCustom?SGAmbientSingle:scene);}
static uint64_t pack(const uint8_t values[6]){
    uint64_t n=0;for(int i=0;i<6;i++)n|=((uint64_t)MIN(values[i],100))<<(7*i);return n;
}
void SGAmbientCustomWeights(uint8_t weights[6]){
    static const uint8_t initial[6]={60,0,20,0,15,0};
    NSInteger n=SGInt(SGKeyAmbientCustomMix,(NSInteger)pack(initial));
    if(n<0||((uint64_t)n>>42)!=0){memcpy(weights,initial,6);return;}
    for(int i=0;i<6;i++)weights[i]=(uint8_t)MIN(((uint64_t)n>>(7*i))&127,100);
}
void SGAmbientSetCustomLayer(NSInteger layer,NSInteger percent){
    if(layer<0||layer>=6)return;uint8_t weights[6];SGAmbientCustomWeights(weights);
    weights[layer]=(uint8_t)MAX(0,MIN(100,percent));SGSetInt(SGKeyAmbientCustomMix,(NSInteger)pack(weights));
}
void SGAmbientSceneWeights(uint8_t weights[6]){
    static const uint8_t presets[][6]={{0,0,0,0,0,0},{70,0,24,0,8,0},{0,75,18,0,10,0},{15,0,0,0,55,34}};
    SGAmbientScene scene=SGAmbientSceneNow();
    if(scene==SGAmbientCustom){SGAmbientCustomWeights(weights);return;}
    memcpy(weights,presets[scene],6);
    if(scene==SGAmbientSingle){double sound=SGDSPNumber(SGKeyDSPAmbientSound);weights[isfinite(sound)?(NSInteger)fmax(0,fmin(5,sound)):0]=100;}
}
