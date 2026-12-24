#import "TLStatsGraph.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"
#import "TLDataJSON.h"

@implementation TLStatsGraph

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

@implementation TLStatsGraph$statsGraphAsync

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x4a27eb2dU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xc3e4ddf9U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLStatsGraph$statsGraphAsync *instance = [[TLStatsGraph$statsGraphAsync alloc] init];
    [instance setToken:metaObject->getString((int32_t)0x1e8aa3f5U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.token;
        values->insert(std::make_pair((int32_t)0x1e8aa3f5U, slot));
    }
}

@end

@implementation TLStatsGraph$statsGraphError

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xbedc9822U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x95e3cfdaU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLStatsGraph$statsGraphError *instance = [[TLStatsGraph$statsGraphError alloc] init];
    [instance setError:metaObject->getString((int32_t)0xa0494afbU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.error;
        values->insert(std::make_pair((int32_t)0xa0494afbU, slot));
    }
}

@end

@implementation TLStatsGraph$statsGraph

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x8ea464b6U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x29f5149bU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLStatsGraph$statsGraph *instance = [[TLStatsGraph$statsGraph alloc] init];
    [instance setFlags:metaObject->getInt32((int32_t)0x81915c23U)];
    [instance setJson:metaObject->getObject((int32_t)0x1d8023a7U)];
    [instance setZoom_token:metaObject->getString((int32_t)0xf6634a3aU)];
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
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.json;
        values->insert(std::make_pair((int32_t)0x1d8023a7U, slot));
    }
    if ((self.flags >> 0) & 1)
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeString;
        slot.nativeObject = self.zoom_token;
        values->insert(std::make_pair((int32_t)0xf6634a3aU, slot));
    }
}

@end
