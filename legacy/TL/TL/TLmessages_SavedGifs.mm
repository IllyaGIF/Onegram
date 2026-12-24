#import "TLmessages_SavedGifs.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLmessages_SavedGifs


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

@implementation TLmessages_SavedGifs$messages_savedGifsNotModified

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xe8025ca2U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x47a4a839U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLmessages_SavedGifs$messages_savedGifsNotModified *instance = [[TLmessages_SavedGifs$messages_savedGifsNotModified alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLmessages_SavedGifs$messages_savedGifs

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x2e0709a5U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x3c9b9655U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLmessages_SavedGifs$messages_savedGifs *instance = [[TLmessages_SavedGifs$messages_savedGifs alloc] init];
    [instance setN_hash:metaObject->getInt32((int32_t)0xc152e470U)];
    [instance setGifs:metaObject->getArray((int32_t)0x2e4314f9U)];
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
        slot.nativeObject = self.gifs;
        values->insert(std::make_pair((int32_t)0x2e4314f9U, slot));
    }
}

@end
