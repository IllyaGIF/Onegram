#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#include <dlfcn.h>
#include <errno.h>
#include <pthread.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <unistd.h>

#define ONEGRAM_SYSTEM_STRINGS(ENTRY) \
    ENTRY(UIApplicationLaunchOptionsRemoteNotificationKey, "UIApplicationLaunchOptionsRemoteNotificationKey") \
    ENTRY(UIApplicationLaunchOptionsSourceApplicationKey, "UIApplicationLaunchOptionsSourceApplicationKey") \
    ENTRY(UIApplicationLaunchOptionsURLKey, "UIApplicationLaunchOptionsURLKey") \
    ENTRY(UIDeviceProximityStateDidChangeNotification, "UIDeviceProximityStateDidChangeNotification") \
    ENTRY(UIImagePickerControllerEditedImage, "UIImagePickerControllerEditedImage") \
    ENTRY(UIImagePickerControllerMediaType, "UIImagePickerControllerMediaType") \
    ENTRY(UIImagePickerControllerMediaURL, "UIImagePickerControllerMediaURL") \
    ENTRY(UIKeyboardAnimationCurveUserInfoKey, "UIKeyboardAnimationCurveUserInfoKey") \
    ENTRY(UIKeyboardAnimationDurationUserInfoKey, "UIKeyboardAnimationDurationUserInfoKey") \
    ENTRY(UINibExternalObjects, "UINibExternalObjects") \
    ENTRY(NSURLAuthenticationMethodClientCertificate, "NSURLAuthenticationMethodClientCertificate") \
    ENTRY(NSURLAuthenticationMethodServerTrust, "NSURLAuthenticationMethodServerTrust") \
    ENTRY(AVAudioSessionCategoryPlayAndRecord, "AVAudioSessionCategoryPlayAndRecord") \
    ENTRY(AVAudioSessionCategoryPlayback, "AVAudioSessionCategoryPlayback") \
    ENTRY(kABPersonPhoneIPhoneLabel, "iPhone") \
    ENTRY(kCAFillRuleEvenOdd, "even-odd") \
    ENTRY(kCALineCapButt, "butt") \
    ENTRY(kCALineCapRound, "round") \
    ENTRY(kCALineJoinBevel, "bevel") \
    ENTRY(kCALineJoinMiter, "miter") \
    ENTRY(kCALineJoinRound, "round") \
    ENTRY(kCAMediaTimingFunctionDefault, "default") \
    ENTRY(kSecAttrAccessGroup, "agrp") \
    ENTRY(kUTTagClassFilenameExtension, "public.filename-extension") \
    ENTRY(kUTTagClassMIMEType, "public.mime-type") \
    ENTRY(kUTTypeData, "public.data") \
    ENTRY(kUTTypeGIF, "com.compuserve.gif") \
    ENTRY(kUTTypeImage, "public.image") \
    ENTRY(kUTTypeJPEG, "public.jpeg") \
    ENTRY(kUTTypeMovie, "public.movie") \
    ENTRY(kUTTypePNG, "public.png") \
    ENTRY(kUTTypeURL, "public.url") \
    ENTRY(kUTTypeUTF8PlainText, "public.utf8-plain-text")

#define ONEGRAM_DEFINE_SYSTEM_STRING(name, value) CFStringRef Onegram_##name __asm__("_" #name) = CFSTR(value);
ONEGRAM_SYSTEM_STRINGS(ONEGRAM_DEFINE_SYSTEM_STRING)

CGFloat UINavigationControllerHideShowBarDuration = 0.2f;
float UIScrollViewDecelerationRateFast = 0.99f;
float UIScrollViewDecelerationRateNormal = 0.998f;

uint64_t UIAccessibilityTraitNone = 0;
uint64_t UIAccessibilityTraitButton = 1 << 0;
uint64_t UIAccessibilityTraitLink = 1 << 1;
uint64_t UIAccessibilityTraitSelected = 1 << 3;
uint64_t UIAccessibilityTraitNotEnabled = 1 << 8;
uint32_t UIAccessibilityScreenChangedNotification = 1000;
uint32_t UIAccessibilityLayoutChangedNotification = 1001;

typedef void (*OnegramAccessibilityPostFunction)(uint32_t notification, id argument);
typedef CFStringRef (*OnegramCreateTypeIdentifierFunction)(CFStringRef tagClass, CFStringRef tag, CFStringRef conformingType);
typedef CFStringRef (*OnegramCopyTypeTagFunction)(CFStringRef typeIdentifier, CFStringRef tagClass);
typedef int (*OnegramAlignedAllocationFunction)(void **memory, size_t alignment, size_t size);

static OnegramAccessibilityPostFunction OnegramNativeAccessibilityPost = NULL;
static OnegramCreateTypeIdentifierFunction OnegramNativeCreateTypeIdentifier = NULL;
static OnegramCopyTypeTagFunction OnegramNativeCopyTypeTag = NULL;

static void OnegramAdoptNativeValue(const char *name, void *storage, size_t size)
{
    const void *nativeValue = dlsym(RTLD_NEXT, name);
    if (nativeValue != NULL && nativeValue != storage)
        memcpy(storage, nativeValue, size);
}

__attribute__((constructor)) static void OnegramAdoptNativeSymbols(void)
{
#define ONEGRAM_ADOPT_SYSTEM_STRING(name, value) OnegramAdoptNativeValue(#name, &Onegram_##name, sizeof(Onegram_##name));
    ONEGRAM_SYSTEM_STRINGS(ONEGRAM_ADOPT_SYSTEM_STRING)
#define ONEGRAM_ADOPT_SYSTEM_VALUE(name) OnegramAdoptNativeValue(#name, &name, sizeof(name))
    ONEGRAM_ADOPT_SYSTEM_VALUE(UINavigationControllerHideShowBarDuration);
    ONEGRAM_ADOPT_SYSTEM_VALUE(UIScrollViewDecelerationRateFast);
    ONEGRAM_ADOPT_SYSTEM_VALUE(UIScrollViewDecelerationRateNormal);
    ONEGRAM_ADOPT_SYSTEM_VALUE(UIAccessibilityTraitNone);
    ONEGRAM_ADOPT_SYSTEM_VALUE(UIAccessibilityTraitButton);
    ONEGRAM_ADOPT_SYSTEM_VALUE(UIAccessibilityTraitLink);
    ONEGRAM_ADOPT_SYSTEM_VALUE(UIAccessibilityTraitSelected);
    ONEGRAM_ADOPT_SYSTEM_VALUE(UIAccessibilityTraitNotEnabled);
    ONEGRAM_ADOPT_SYSTEM_VALUE(UIAccessibilityScreenChangedNotification);
    ONEGRAM_ADOPT_SYSTEM_VALUE(UIAccessibilityLayoutChangedNotification);
    OnegramNativeAccessibilityPost = (OnegramAccessibilityPostFunction)dlsym(RTLD_NEXT, "UIAccessibilityPostNotification");
    OnegramNativeCreateTypeIdentifier = (OnegramCreateTypeIdentifierFunction)dlsym(RTLD_NEXT, "UTTypeCreatePreferredIdentifierForTag");
    OnegramNativeCopyTypeTag = (OnegramCopyTypeTagFunction)dlsym(RTLD_NEXT, "UTTypeCopyPreferredTagWithClass");
}

void UIAccessibilityPostNotification(uint32_t notification, id argument)
{
    if (OnegramNativeAccessibilityPost != NULL)
        OnegramNativeAccessibilityPost(notification, argument);
}

typedef struct
{
    const char *typeIdentifier;
    const char *filenameExtension;
    const char *mimeType;
} OnegramFileType;

static const OnegramFileType OnegramFileTypes[] =
{
    { "public.jpeg", "jpeg", "image/jpeg" },
    { "public.jpeg", "jpg", "image/jpeg" },
    { "public.png", "png", "image/png" },
    { "com.compuserve.gif", "gif", "image/gif" },
    { "public.tiff", "tiff", "image/tiff" },
    { "public.tiff", "tif", "image/tiff" },
    { "com.microsoft.bmp", "bmp", "image/bmp" },
    { "com.microsoft.ico", "ico", "image/vnd.microsoft.icon" },
    { "public.svg-image", "svg", "image/svg+xml" },
    { "org.webmproject.webp", "webp", "image/webp" },
    { "com.apple.quicktime-movie", "mov", "video/quicktime" },
    { "com.apple.quicktime-movie", "qt", "video/quicktime" },
    { "public.mpeg-4", "mp4", "video/mp4" },
    { "com.apple.m4v-video", "m4v", "video/x-m4v" },
    { "public.mpeg", "mpg", "video/mpeg" },
    { "public.mpeg", "mpeg", "video/mpeg" },
    { "public.3gpp", "3gp", "video/3gpp" },
    { "public.avi", "avi", "video/avi" },
    { "public.mp3", "mp3", "audio/mpeg" },
    { "public.mpeg-4-audio", "m4a", "audio/mp4" },
    { "public.aac-audio", "aac", "audio/aac" },
    { "com.microsoft.waveform-audio", "wav", "audio/wav" },
    { "public.aiff-audio", "aiff", "audio/aiff" },
    { "public.aiff-audio", "aif", "audio/aiff" },
    { "public.plain-text", "txt", "text/plain" },
    { "public.html", "html", "text/html" },
    { "public.html", "htm", "text/html" },
    { "public.xml", "xml", "application/xml" },
    { "public.rtf", "rtf", "text/rtf" },
    { "public.vcard", "vcf", "text/vcard" },
    { "public.comma-separated-values-text", "csv", "text/csv" },
    { "public.json", "json", "application/json" },
    { "com.adobe.pdf", "pdf", "application/pdf" },
    { "public.zip-archive", "zip", "application/zip" },
    { "org.gnu.gnu-zip-archive", "gz", "application/x-gzip" },
    { "public.tar-archive", "tar", "application/x-tar" },
    { "com.microsoft.word.doc", "doc", "application/msword" },
    { "com.microsoft.excel.xls", "xls", "application/vnd.ms-excel" },
    { "com.microsoft.powerpoint.ppt", "ppt", "application/vnd.ms-powerpoint" },
    { "org.openxmlformats.wordprocessingml.document", "docx", "application/vnd.openxmlformats-officedocument.wordprocessingml.document" },
    { "org.openxmlformats.spreadsheetml.sheet", "xlsx", "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet" },
    { "org.openxmlformats.presentationml.presentation", "pptx", "application/vnd.openxmlformats-officedocument.presentationml.presentation" }
};

static const char *OnegramFileTypeTag(const OnegramFileType *fileType, CFStringRef tagClass)
{
    if (CFEqual(tagClass, Onegram_kUTTagClassFilenameExtension))
        return fileType->filenameExtension;
    if (CFEqual(tagClass, Onegram_kUTTagClassMIMEType))
        return fileType->mimeType;
    return NULL;
}

CFStringRef UTTypeCreatePreferredIdentifierForTag(CFStringRef tagClass, CFStringRef tag, CFStringRef conformingType)
{
    if (OnegramNativeCreateTypeIdentifier != NULL)
        return OnegramNativeCreateTypeIdentifier(tagClass, tag, conformingType);
    if (tagClass == NULL || tag == NULL)
        return NULL;
    const char *requestedTag = [(NSString *)tag UTF8String];
    for (size_t index = 0; index < sizeof(OnegramFileTypes) / sizeof(OnegramFileTypes[0]); index++)
    {
        const char *knownTag = OnegramFileTypeTag(&OnegramFileTypes[index], tagClass);
        if (knownTag != NULL && strcasecmp(knownTag, requestedTag) == 0)
            return CFStringCreateWithCString(NULL, OnegramFileTypes[index].typeIdentifier, kCFStringEncodingUTF8);
    }
    return NULL;
}

CFStringRef UTTypeCopyPreferredTagWithClass(CFStringRef typeIdentifier, CFStringRef tagClass)
{
    if (OnegramNativeCopyTypeTag != NULL)
        return OnegramNativeCopyTypeTag(typeIdentifier, tagClass);
    if (typeIdentifier == NULL || tagClass == NULL)
        return NULL;
    const char *requestedType = [(NSString *)typeIdentifier UTF8String];
    for (size_t index = 0; index < sizeof(OnegramFileTypes) / sizeof(OnegramFileTypes[0]); index++)
    {
        const char *knownTag = OnegramFileTypeTag(&OnegramFileTypes[index], tagClass);
        if (knownTag != NULL && strcasecmp(OnegramFileTypes[index].typeIdentifier, requestedType) == 0)
            return CFStringCreateWithCString(NULL, knownTag, kCFStringEncodingUTF8);
    }
    return NULL;
}

static pthread_once_t OnegramAlignedAllocationOnce = PTHREAD_ONCE_INIT;
static OnegramAlignedAllocationFunction OnegramNativeAlignedAllocation = NULL;

static void OnegramResolveAlignedAllocation(void)
{
    OnegramNativeAlignedAllocation = (OnegramAlignedAllocationFunction)dlsym(RTLD_NEXT, "posix_memalign");
}

int posix_memalign(void **memory, size_t alignment, size_t size)
{
    pthread_once(&OnegramAlignedAllocationOnce, OnegramResolveAlignedAllocation);
    if (OnegramNativeAlignedAllocation != NULL)
        return OnegramNativeAlignedAllocation(memory, alignment, size);
    if (alignment < sizeof(void *) || (alignment & (alignment - 1)) != 0)
        return EINVAL;
    if (alignment > (size_t)getpagesize())
        return ENOMEM;
    void *allocation = valloc(size);
    if (allocation == NULL)
        return ENOMEM;
    *memory = allocation;
    return 0;
}
