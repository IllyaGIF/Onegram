#import "TLBotInfo.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLBotInfo


- (int32_t)TLconstructorSignature
{
    return 0;
}

- (int32_t)TLconstructorName
{
    return 0;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    return nil;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}


@end

@implementation TLBotInfo$botInfo

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x98e81d3aU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x1db27dc2U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLBotInfo$botInfo *instance = [[TLBotInfo$botInfo alloc] init];
    [instance setUser_id:metaObject->getInt64((int32_t)0xafdf4073U)];
    [instance setN_description:metaObject->getString((int32_t)0x9e47ce86U)];
    [instance setCommands:metaObject->getArray((int32_t)0x1780d851U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.user_id;
        values->insert(std::make_pair((int32_t)0xafdf4073U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.n_description;
        values->insert(std::make_pair((int32_t)0x9e47ce86U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.commands;
        values->insert(std::make_pair((int32_t)0x1780d851U, slot));
    }
}

@end

