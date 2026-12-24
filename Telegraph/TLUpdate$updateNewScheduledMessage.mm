#import "TLUpdate$updateNewScheduledMessage.h"

#import "TLMetaClassStore.h"
#import "TLMessage.h"

@implementation TLUpdate$updateNewScheduledMessage

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x39a51dfb;
}

- (int32_t)TLconstructorName
{
    return -1;
}

- (void)TLserialize:(NSOutputStream *)__unused os
{
    TGLog(@"***** TLUpdate$updateNewScheduledMessage serialization not supported");
}

- (id<TLObject>)TLdeserialize:(NSInputStream *)is signature:(int32_t)__unused signature environment:(id<TLSerializationEnvironment>)environment context:(TLSerializationContext *)__unused context error:(__autoreleasing NSError **)error
{
    TLUpdate$updateNewScheduledMessage *result = [[TLUpdate$updateNewScheduledMessage alloc] init];
    
    int32_t messageSignature = [is readInt32];
    id message = TLMetaClassStore::constructObject(is, messageSignature, environment, nil, error);
    if (error != NULL && *error != nil)
        return nil;
    if ([message isKindOfClass:[TLMessage class]])
        result.message = message;
    
    return result;
}

@end
