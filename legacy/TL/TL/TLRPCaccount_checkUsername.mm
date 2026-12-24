#import "TLRPCaccount_checkUsername.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLRPCaccount_checkUsername

- (int)layerVersion
{
    return 18;
}

- (int)impliedResponseSignature
{
    return 0;
}

- (Class)responseClass
{
    return [NSNumber class];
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

@implementation TLRPCaccount_checkUsername$account_checkUsername

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x2714d86cU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x88dd0547U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCaccount_checkUsername$account_checkUsername *instance = [[TLRPCaccount_checkUsername$account_checkUsername alloc] init];
    [instance setUsername:metaObject->getString((int32_t)0x626830caU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.username;
        values->insert(std::make_pair((int32_t)0x626830caU, slot));
    }
}

@end
