#import "Core/SGCore.h"
#import "Shared/AudioEffects/AudioEffects.h"
NSUInteger applyAmbient, applyOther;
void SGDSPApply(NSString *effect) {
    if ([effect isEqualToString:SGKeyDSPAmbient]) applyAmbient++; else applyOther++;
}
