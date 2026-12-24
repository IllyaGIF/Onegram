#import "TLWalletState.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

@implementation TLWalletState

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

@implementation TLWalletState$walletStateEmpty

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x9cb9b2ecU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x76236ca1U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLWalletState$walletStateEmpty *instance = [[TLWalletState$walletStateEmpty alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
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
}

@end

@implementation TLWalletState$walletState

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x95c5346bU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xe8847520U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLWalletState$walletState *instance = [[TLWalletState$walletState alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setAddress:metaObject->getString((int32_t)0x1a893feaU)];
    [instance setPublic_key:metaObject->getBytes((int32_t)0x2f97cb8aU)];
    [instance setBalance:metaObject->getInt64((int32_t)0x8ccb5766U)];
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
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.address;
        values->insert(std::make_pair((int32_t)0x1a893feaU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.public_key;
        values->insert(std::make_pair((int32_t)0x2f97cb8aU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt64;
        slot.primitive.int64Value = self.balance;
        values->insert(std::make_pair((int32_t)0x8ccb5766U, slot));
    }
}

@end
