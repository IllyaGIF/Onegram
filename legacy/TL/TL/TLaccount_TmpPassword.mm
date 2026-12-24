#import "TLaccount_TmpPassword.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLaccount_TmpPassword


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

@implementation TLaccount_TmpPassword$account_tmpPassword

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xdb64fd34U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xe1e01797U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLaccount_TmpPassword$account_tmpPassword *instance = [[TLaccount_TmpPassword$account_tmpPassword alloc] init];
    [instance setTmp_password:metaObject->getBytes((int32_t)0xfdc77144U)];
    [instance setValid_until:metaObject->getInt32((int32_t)0x46f4d603U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeBytes;
        slot.nativeObject = self.tmp_password;
        values->insert(std::make_pair((int32_t)0xfdc77144U, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.valid_until;
        values->insert(std::make_pair((int32_t)0x46f4d603U, slot));
    }
}

@end
