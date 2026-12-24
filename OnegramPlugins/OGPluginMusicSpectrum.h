#import <Foundation/Foundation.h>

#ifdef __cplusplus
extern "C" {
#endif

void OGPluginMusicSpectrumSetActive(BOOL active);
void OGPluginMusicSpectrumSubmitPCM(const int16_t *samples, uint32_t frames, uint32_t channels);
BOOL OGPluginMusicSpectrumCopyBands(float *bands, NSUInteger count);

#ifdef __cplusplus
}
#endif
