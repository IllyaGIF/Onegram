#import "TLUpdate$updateUserEmojiStatus.h"

#import "TGEmojiStatusParsing.h"
#import "TLMetaClassStore.h"

@implementation TLUpdate$updateUserEmojiStatus

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x28373599;
}

- (int32_t)TLconstructorName
{
    return -1;
}

- (void)TLserialize:(NSOutputStream *)__unused os
{
    TGLog(@"***** TLUpdate$updateUserEmojiStatus serialization not supported");
}

- (id<TLObject>)TLdeserialize:(NSInputStream *)is signature:(int32_t)__unused signature environment:(id<TLSerializationEnvironment>)environment context:(TLSerializationContext *)__unused context error:(__autoreleasing NSError **)error
{
    TLUpdate$updateUserEmojiStatus *result = [[TLUpdate$updateUserEmojiStatus alloc] init];
    result.user_id = [is readInt64];
    int32_t statusSignature = [is readInt32];
    TGParsedEmojiStatus status = TGParseEmojiStatus(is, statusSignature, environment, error);
    if (error != NULL && *error != nil)
        return nil;
    result.documentId = status.documentId;
    result.collectibleId = status.collectibleId;
    result.until = status.until;
    return result;
}

@end
