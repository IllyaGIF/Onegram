#import "TLUpdate$updateDeleteScheduledMessages.h"

#import "TLMetaClassStore.h"
#import "TLPeer.h"

@implementation TLUpdate$updateDeleteScheduledMessages

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xf2a71983;
}

- (int32_t)TLconstructorName
{
    return -1;
}

- (void)TLserialize:(NSOutputStream *)__unused os
{
    TGLog(@"***** TLUpdate$updateDeleteScheduledMessages serialization not supported");
}

- (NSArray *)readIdentifiers:(NSInputStream *)is
{
    [is readInt32];
    int32_t count = [is readInt32];
    NSMutableArray *identifiers = [[NSMutableArray alloc] init];
    for (int32_t i = 0; i < count; i++)
        [identifiers addObject:@([is readInt32])];
    return identifiers;
}

- (id<TLObject>)TLdeserialize:(NSInputStream *)is signature:(int32_t)__unused signature environment:(id<TLSerializationEnvironment>)environment context:(TLSerializationContext *)__unused context error:(__autoreleasing NSError **)error
{
    TLUpdate$updateDeleteScheduledMessages *result = [[TLUpdate$updateDeleteScheduledMessages alloc] init];
    
    int32_t flags = [is readInt32];
    result.flags = flags;
    
    int32_t peerSignature = [is readInt32];
    id peer = TLMetaClassStore::constructObject(is, peerSignature, environment, nil, error);
    if (error != NULL && *error != nil)
        return nil;
    if ([peer isKindOfClass:[TLPeer class]])
        result.peer = peer;
    
    result.messages = [self readIdentifiers:is];
    if (flags & (1 << 0))
        result.sent_messages = [self readIdentifiers:is];
    
    return result;
}

@end
