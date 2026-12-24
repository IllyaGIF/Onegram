#import "OGPluginMusicSpectrum.h"
#import "OGPlugins.h"

#if OG_PLUGINS_AVAILABLE

#import <Accelerate/Accelerate.h>
#import <QuartzCore/QuartzCore.h>
#import <dlfcn.h>
#import <math.h>
#import <pthread.h>
#import <string.h>

static const NSUInteger OGMusicSpectrumSize = 256;
static const NSUInteger OGMusicSpectrumBands = 16;
static pthread_mutex_t OGMusicSpectrumLock = PTHREAD_MUTEX_INITIALIZER;
static int16_t OGMusicSpectrumInput[256];
static float OGMusicSpectrumValues[16];
static CFTimeInterval OGMusicSpectrumUpdated;
static volatile int32_t OGMusicSpectrumPending;
static volatile int32_t OGMusicSpectrumActive;
static volatile int32_t OGMusicSpectrumSequence;
static dispatch_queue_t OGMusicSpectrumQueue;

static void OGMusicSpectrumAnalyze(const int16_t *samples)
{
    float real[256], imaginary[256];
    for (NSUInteger i = 0; i < OGMusicSpectrumSize; i++)
    {
        CGFloat position = (CGFloat)i / (OGMusicSpectrumSize - 1);
        real[i] = (samples[i] / 32768.0f) * (0.5f - 0.5f * cosf(2.0f * M_PI * position));
        imaginary[i] = 0;
    }
    static FFTSetup setup;
    static void (*acceleratedFFT)(FFTSetup, DSPSplitComplex *, vDSP_Stride, vDSP_Length, FFTDirection);
    static dispatch_once_t once;
    dispatch_once(&once, ^
    {
        void *framework = dlopen("/System/Library/Frameworks/Accelerate.framework/Accelerate", RTLD_LAZY | RTLD_LOCAL);
        FFTSetup (*create)(vDSP_Length, FFTRadix) = framework ? dlsym(framework, "vDSP_create_fftsetup") : NULL;
        acceleratedFFT = framework ? dlsym(framework, "vDSP_fft_zip") : NULL;
        if (create != NULL && acceleratedFFT != NULL)
            setup = create(8, kFFTRadix2);
    });
    if (setup != NULL)
    {
        DSPSplitComplex split = { .realp = real, .imagp = imaginary };
        acceleratedFFT(setup, &split, 1, 8, FFT_FORWARD);
    }
    else
    {
        for (NSUInteger i = 1, j = 0; i < OGMusicSpectrumSize; i++)
        {
            NSUInteger bit = OGMusicSpectrumSize >> 1;
            while (j & bit)
            {
                j ^= bit;
                bit >>= 1;
            }
            j ^= bit;
            if (i < j)
            {
                float temporary = real[i];
                real[i] = real[j];
                real[j] = temporary;
            }
        }
        for (NSUInteger length = 2; length <= OGMusicSpectrumSize; length <<= 1)
        {
            NSUInteger half = length / 2;
            float rotation = -2.0f * M_PI / length;
            for (NSUInteger start = 0; start < OGMusicSpectrumSize; start += length)
                for (NSUInteger offset = 0; offset < half; offset++)
                {
                    float angle = rotation * offset;
                    float cosine = cosf(angle), sine = sinf(angle);
                    NSUInteger left = start + offset, right = left + half;
                    float newReal = cosine * real[right] - sine * imaginary[right];
                    float newImaginary = sine * real[right] + cosine * imaginary[right];
                    real[right] = real[left] - newReal;
                    imaginary[right] = imaginary[left] - newImaginary;
                    real[left] += newReal;
                    imaginary[left] += newImaginary;
                }
        }
    }
    float values[16];
    for (NSUInteger band = 0; band < OGMusicSpectrumBands; band++)
    {
        NSUInteger first = 1 + band * band / 2;
        NSUInteger last = MIN(OGMusicSpectrumSize / 2, 1 + (band + 1) * (band + 1) / 2);
        float maximum = 0;
        for (NSUInteger i = first; i < last; i++)
        {
            float magnitude = sqrtf(real[i] * real[i] + imaginary[i] * imaginary[i]);
            if (magnitude > maximum)
                maximum = magnitude;
        }
        values[band] = MIN(1.0f, sqrtf(maximum / 28.0f));
    }
    pthread_mutex_lock(&OGMusicSpectrumLock);
    memcpy(OGMusicSpectrumValues, values, sizeof(values));
    OGMusicSpectrumUpdated = CACurrentMediaTime();
    pthread_mutex_unlock(&OGMusicSpectrumLock);
}

void OGPluginMusicSpectrumSetActive(BOOL active)
{
    if (active)
    {
        static dispatch_once_t once;
        dispatch_once(&once, ^{ OGMusicSpectrumQueue = dispatch_queue_create("onegram.music.spectrum", DISPATCH_QUEUE_SERIAL); });
    }
    __sync_lock_test_and_set(&OGMusicSpectrumActive, active ? 1 : 0);
}

void OGPluginMusicSpectrumSubmitPCM(const int16_t *samples, uint32_t frames, uint32_t channels)
{
    if (!OGMusicSpectrumActive || samples == NULL || frames < OGMusicSpectrumSize || (channels != 1 && channels != 2))
        return;
    if ((__sync_add_and_fetch(&OGMusicSpectrumSequence, 1) & 7) != 0)
        return;
    if (!__sync_bool_compare_and_swap(&OGMusicSpectrumPending, 0, 1))
        return;
    uint32_t stride = MAX(1u, frames / (uint32_t)OGMusicSpectrumSize);
    for (NSUInteger i = 0; i < OGMusicSpectrumSize; i++)
    {
        NSUInteger index = MIN(frames - 1, (uint32_t)i * stride) * channels;
        OGMusicSpectrumInput[i] = channels == 1 ? samples[index] : (int16_t)(((int32_t)samples[index] + samples[index + 1]) / 2);
    }
    dispatch_async(OGMusicSpectrumQueue, ^
    {
        OGMusicSpectrumAnalyze(OGMusicSpectrumInput);
        __sync_lock_test_and_set(&OGMusicSpectrumPending, 0);
    });
}

BOOL OGPluginMusicSpectrumCopyBands(float *bands, NSUInteger count)
{
    if (bands == NULL || count < OGMusicSpectrumBands)
        return NO;
    pthread_mutex_lock(&OGMusicSpectrumLock);
    BOOL recent = OGMusicSpectrumActive && CACurrentMediaTime() - OGMusicSpectrumUpdated < 0.6;
    if (recent)
        memcpy(bands, OGMusicSpectrumValues, sizeof(OGMusicSpectrumValues));
    else
        memset(bands, 0, sizeof(OGMusicSpectrumValues));
    pthread_mutex_unlock(&OGMusicSpectrumLock);
    return recent;
}

#endif
