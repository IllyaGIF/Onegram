#import "TLauth_Authorization$auth_authorization.h"

#import "TLMetaClassStore.h"

@implementation TLauth_Authorization$auth_authorization

- (void)TLserialize:(NSOutputStream *)__unused os
{
    TGLog(@"***** TLauth_Authorization$auth_authorization serialization not supported");
}

- (id<TLObject>)TLdeserialize:(NSInputStream *)is signature:(int32_t)__unused signature environment:(id<TLSerializationEnvironment>)__unused environment context:(TLSerializationContext *)__unused context error:(__autoreleasing NSError **)__unused error
{
    TLauth_Authorization$auth_authorization *authorization = [[TLauth_Authorization$auth_authorization alloc] init];
    const int32_t presentFields = [is readInt32];
    const bool hasTemporarySessions = (presentFields & 0x1) != 0;
    const bool hasReloginDays = (presentFields & 0x2) != 0;
    const bool hasFutureToken = (presentFields & 0x4) != 0;
    
    authorization.flags = presentFields;
    if (hasTemporarySessions)
        authorization.tmp_sessions = [is readInt32];
    const int32_t reloginDays = hasReloginDays ? [is readInt32] : 0;
    NSData *futureToken = hasFutureToken ? [is readBytes] : nil;
    const int32_t userConstructor = [is readInt32];
    TGLog(@"AUTH authorization fields=0x%x sessions=%d relogin=%d token=%d user=0x%08x", presentFields, authorization.tmp_sessions, reloginDays, (int)futureToken.length, userConstructor);
    
    authorization.user = TLMetaClassStore::constructObject(is, userConstructor, environment, nil, error);
    const bool failed = error != nil && *error != nil;
    return failed ? nil : authorization;
}

@end
