#import "TLRPCmessages_readMessageContents.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLmessages_AffectedMessages.h"

@implementation TLRPCmessages_readMessageContents

- (int)layerVersion
{
    return 24;
}

- (int)impliedResponseSignature
{
    return (int)0x84d19185U;
}

- (Class)responseClass
{
    return [TLmessages_AffectedMessages class];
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

@implementation TLRPCmessages_readMessageContents$messages_readMessageContents

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x36a73f77U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x40cdc0b4U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_readMessageContents$messages_readMessageContents *instance = [[TLRPCmessages_readMessageContents$messages_readMessageContents alloc] init];
    [instance setN_id:metaObject->getArray((int32_t)0x7a5601fbU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
}

@end
