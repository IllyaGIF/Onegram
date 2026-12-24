#import "TLInputGame.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLInputUser.h"

@implementation TLInputGame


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

@implementation TLInputGame$inputGameID

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x32c3e77U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x36fc6ad3U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputGame$inputGameID *instance = [[TLInputGame$inputGameID alloc] init];
    [instance setN_id:metaObject->getInt64((int32_t)0x7a5601fbU)];
    [instance setAccess_hash:metaObject->getInt64((int32_t)0x8f305224U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.n_id;
        values->insert(std::make_pair((int32_t)0x7a5601fbU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.access_hash;
        values->insert(std::make_pair((int32_t)0x8f305224U, slot));
    }
}

@end

@implementation TLInputGame$inputGameShortName

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xc331e80aU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xa326b4d4U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLInputGame$inputGameShortName *instance = [[TLInputGame$inputGameShortName alloc] init];
    [instance setBot_id:metaObject->getObject((int32_t)0x214f3dbaU)];
    [instance setShort_name:metaObject->getString((int32_t)0xfccec594U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.bot_id;
        values->insert(std::make_pair((int32_t)0x214f3dbaU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.short_name;
        values->insert(std::make_pair((int32_t)0xfccec594U, slot));
    }
}

@end
