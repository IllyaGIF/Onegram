#import "TLstats_PublicForwards.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

@implementation TLstats_PublicForwards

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

@implementation TLstats_PublicForwards$stats_publicForwards

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x93037e20U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x362e25c8U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLstats_PublicForwards$stats_publicForwards *instance = [[TLstats_PublicForwards$stats_publicForwards alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setCount:metaObject->getInt32((int32_t)0x5fa6aa74U)];
    [instance setForwards:metaObject->getArray((int32_t)0x4b74fcd5U)];
    [instance setNext_offset:metaObject->getString((int32_t)0x873f1f36U)];
    [instance setChats:metaObject->getArray((int32_t)0x4240ad02U)];
    [instance setUsers:metaObject->getArray((int32_t)0x933e5ff3U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.flags;
        values->insert(std::make_pair((int32_t)0x81915c23U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.count;
        values->insert(std::make_pair((int32_t)0x5fa6aa74U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.forwards;
        values->insert(std::make_pair((int32_t)0x4b74fcd5U, slot));
    }
    if ((self.flags >> 0) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.next_offset;
        values->insert(std::make_pair((int32_t)0x873f1f36U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.chats;
        values->insert(std::make_pair((int32_t)0x4240ad02U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.users;
        values->insert(std::make_pair((int32_t)0x933e5ff3U, slot));
    }
}

@end
