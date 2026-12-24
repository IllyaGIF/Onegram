#import "TLRPChelp_getPeerProfileColors.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLhelp_PeerColors.h"

@implementation TLRPChelp_getPeerProfileColors

- (int)layerVersion
{
    return 233;
}

- (int)impliedResponseSignature
{
    return 0;
}

- (Class)responseClass
{
    return [TLhelp_PeerColors class];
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

@implementation TLRPChelp_getPeerProfileColors$help_getPeerProfileColors

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xabcfa9fdU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x28e31a0dU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPChelp_getPeerProfileColors$help_getPeerProfileColors *instance = [[TLRPChelp_getPeerProfileColors$help_getPeerProfileColors alloc] init];
    [instance setN_hash:metaObject->getInt32((int32_t)0xc152e470U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.n_hash;
        values->insert(std::make_pair((int32_t)0xc152e470U, slot));
    }
}

@end
