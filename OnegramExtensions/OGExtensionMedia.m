#import "OGExtensionMedia.h"

#import "../submodules/MtProtoKit/MTProtoKit/MTBuffer.h"

static const int32_t OGExtensionVector = (int32_t)0x1cb5c415;
static const int32_t OGExtensionInputMediaUploadedPhoto = (int32_t)0x1e287d04;
static const int32_t OGExtensionInputMediaUploadedDocument = (int32_t)0x5b38c6c1;
static const int32_t OGExtensionDocumentAttributeFilename = (int32_t)0x15590068;
static const int32_t OGExtensionDocumentAttributeVideo = (int32_t)0x0ef02ce6;
static const int32_t OGExtensionDocumentAttributeAudio = (int32_t)0x9852f9c6;

static const int32_t OGExtensionDocumentFlagThumbnail = 1 << 2;
static const int32_t OGExtensionVideoFlagSupportsStreaming = 1 << 1;
static const int32_t OGExtensionAudioFlagTitle = 1 << 0;
static const int32_t OGExtensionAudioFlagPerformer = 1 << 1;

NSData *OGExtensionFilenameAttribute(NSString *fileName)
{
    MTBuffer *buffer = [[MTBuffer alloc] init];
    [buffer appendInt32:OGExtensionDocumentAttributeFilename];
    [buffer appendTLString:fileName];
    return buffer.data;
}

NSData *OGExtensionVideoAttribute(CGSize size, int32_t duration)
{
    MTBuffer *buffer = [[MTBuffer alloc] init];
    [buffer appendInt32:OGExtensionDocumentAttributeVideo];
    [buffer appendInt32:OGExtensionVideoFlagSupportsStreaming];
    [buffer appendInt32:duration];
    [buffer appendInt32:(int32_t)size.width];
    [buffer appendInt32:(int32_t)size.height];
    return buffer.data;
}

NSData *OGExtensionAudioAttribute(int32_t duration, NSString *title, NSString *performer)
{
    int32_t flags = (title.length == 0 ? 0 : OGExtensionAudioFlagTitle) | (performer.length == 0 ? 0 : OGExtensionAudioFlagPerformer);
    MTBuffer *buffer = [[MTBuffer alloc] init];
    [buffer appendInt32:OGExtensionDocumentAttributeAudio];
    [buffer appendInt32:flags];
    [buffer appendInt32:duration];
    if ((flags & OGExtensionAudioFlagTitle) != 0)
        [buffer appendTLString:title];
    if ((flags & OGExtensionAudioFlagPerformer) != 0)
        [buffer appendTLString:performer];
    return buffer.data;
}

NSData *OGExtensionPhotoMedia(NSData *inputFile)
{
    MTBuffer *buffer = [[MTBuffer alloc] init];
    [buffer appendInt32:OGExtensionInputMediaUploadedPhoto];
    [buffer appendInt32:0];
    [buffer appendBytes:inputFile.bytes length:inputFile.length];
    return buffer.data;
}

NSData *OGExtensionDocumentMedia(NSData *inputFile, NSData *inputThumbnail, NSString *mimeType, NSArray *attributes)
{
    MTBuffer *buffer = [[MTBuffer alloc] init];
    [buffer appendInt32:OGExtensionInputMediaUploadedDocument];
    [buffer appendInt32:inputThumbnail == nil ? 0 : OGExtensionDocumentFlagThumbnail];
    [buffer appendBytes:inputFile.bytes length:inputFile.length];
    if (inputThumbnail != nil)
        [buffer appendBytes:inputThumbnail.bytes length:inputThumbnail.length];
    [buffer appendTLString:mimeType];
    [buffer appendInt32:OGExtensionVector];
    [buffer appendInt32:(int32_t)attributes.count];
    for (NSData *attribute in attributes)
        [buffer appendBytes:attribute.bytes length:attribute.length];
    return buffer.data;
}
