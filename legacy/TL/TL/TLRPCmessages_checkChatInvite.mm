#import "TLRPCmessages_checkChatInvite.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLChatInvite.h"

@implementation TLRPCmessages_checkChatInvite

- (int)layerVersion
{
    return 28;
}

- (int)impliedResponseSignature
{
    return 0;
}

- (Class)responseClass
{
    return [TLChatInvite class];
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    return nil;
}

- (int32_t)TLconstructorName
{
    return 0;
}

- (int32_t)TLconstructorSignature
{
    return 0;
}

@end

@implementation TLRPCmessages_checkChatInvite$messages_checkChatInvite

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x3eadb1bbU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x9fdaa53bU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_checkChatInvite$messages_checkChatInvite *instance = [[TLRPCmessages_checkChatInvite$messages_checkChatInvite alloc] init];
    [instance setN_hash:metaObject->getString((int32_t)0xc152e470U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.n_hash;
        values->insert(std::make_pair((int32_t)0xc152e470U, slot));
    }
}

@end
