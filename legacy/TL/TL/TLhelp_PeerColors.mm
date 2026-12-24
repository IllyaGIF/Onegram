#import "TLhelp_PeerColors.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

@implementation TLhelp_PeerColors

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

@implementation TLhelp_PeerColors$help_peerColorsNotModified

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x2ba1f5ceU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x4e4d3f3bU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLhelp_PeerColors$help_peerColorsNotModified *instance = [[TLhelp_PeerColors$help_peerColorsNotModified alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLhelp_PeerColors$help_peerColors

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xf8ed08U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xd0faf165U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLhelp_PeerColors$help_peerColors *instance = [[TLhelp_PeerColors$help_peerColors alloc] init];
    [instance setN_hash:metaObject->getInt32((int32_t)0xc152e470U)];
    [instance setColors:metaObject->getArray((int32_t)0x9b93eb30U)];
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
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.colors;
        values->insert(std::make_pair((int32_t)0x9b93eb30U, slot));
    }
}

@end
