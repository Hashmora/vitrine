#import <stdbool.h>
#import <stdint.h>
typedef struct SGAmbientRenderState SGAmbientRenderState;
// Main/control thread: create/destroy only when the audio callback is stopped.
SGAmbientRenderState *SGAmbientRenderCreate(double rate, int sound, double levelPercent);
void SGAmbientRenderFree(SGAmbientRenderState *state);
// Atomic update from the UI; the callback owns all generator states and fades.
void SGAmbientRenderSelect(SGAmbientRenderState *state, int sound, double levelPercent);
// The six relative levels (0...100) are published as one atomic scene.
void SGAmbientRenderSetMix(SGAmbientRenderState *state, const uint8_t weights[6], double levelPercent);
// Stereo noninterleaved floating point; overwrites samples. No locks, allocations or I/O.
void SGAmbientRender(SGAmbientRenderState *state, float *left, float *right, uint32_t frames);
