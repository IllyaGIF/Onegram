#import "TGStructuredMediaAttachment.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/NSInputStream+TL.h"

@implementation TGStructuredMediaAttachment

- (instancetype)initWithCoder:(NSCoder *)__unused coder
{
    return [self init];
}

- (void)encodeWithCoder:(NSCoder *)__unused coder
{
}

- (void)serialize:(NSMutableData *)data
{
    NSData *serializedData = [NSKeyedArchiver archivedDataWithRootObject:self];
    int32_t length = (int32_t)serializedData.length;
    [data appendBytes:&length length:4];
    [data appendData:serializedData];
}

- (TGMediaAttachment *)parseMediaAttachment:(NSInputStream *)is
{
    int32_t length = [is readInt32];
    NSData *data = [is readData:length];
    @try
    {
        id attachment = [NSKeyedUnarchiver unarchiveObjectWithData:data];
        if ([attachment isKindOfClass:[self class]])
            return attachment;
    }
    @catch (__unused NSException *exception)
    {
    }
    return nil;
}

- (TGStructuredMediaAttachment *)attachmentForSending
{
    return self;
}

- (TGTLDynamicObject *)telegraphInputMedia
{
    return nil;
}

- (NSString *)previewText
{
    return @"";
}

- (NSString *)chatListTextWithAttachments:(NSArray *)__unused attachments isChannelGroup:(bool)__unused isChannelGroup
{
    return [self previewText];
}

+ (instancetype)attachmentInMediaAttachments:(NSArray *)mediaAttachments
{
    for (id attachment in mediaAttachments)
    {
        if ([attachment isKindOfClass:self])
            return attachment;
    }
    return nil;
}

+ (instancetype)attachmentInMessage:(TGMessage *)message
{
    return [self attachmentInMediaAttachments:message.mediaAttachments];
}

@end
