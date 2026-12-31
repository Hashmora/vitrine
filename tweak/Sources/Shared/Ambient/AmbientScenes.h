#import <Foundation/Foundation.h>
// Standalone sound only. The original ambient-under-music DSP keeps its single sound.
#define SGKeyAmbientScene @"spotifyglass.ambient.scene"
#define SGKeyAmbientCustomMix @"spotifyglass.ambient.customMix"
typedef NS_ENUM(NSInteger, SGAmbientScene) {
    SGAmbientSingle=0, SGAmbientRainWindow, SGAmbientCoast, SGAmbientFocus, SGAmbientCustom
};
NSArray<NSString *> *SGAmbientSceneNames(void);
SGAmbientScene SGAmbientSceneNow(void);
void SGAmbientSetScene(SGAmbientScene scene);
void SGAmbientSceneWeights(uint8_t weights[6]);
void SGAmbientCustomWeights(uint8_t weights[6]);
void SGAmbientSetCustomLayer(NSInteger layer, NSInteger percent);
