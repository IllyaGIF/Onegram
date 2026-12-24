#import "TLRPCphone_saveCallDebug.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLDataJSON.h"
#import "TLInputPhoneCall.h"

@implementation TLRPCphone_saveCallDebug

- (int)layerVersion
{
    return 64;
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

@implementation TLRPCphone_saveCallDebug$phone_saveCallDebug

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x277add7eU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xdec7584U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCphone_saveCallDebug$phone_saveCallDebug *instance = [[TLRPCphone_saveCallDebug$phone_saveCallDebug alloc] init];
    [instance setPeer:metaObject->getObject((int32_t)0x9344c37dU)];
    [instance setDebug:metaObject->getObject((int32_t)0x859bf05aU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.peer;
        values->insert(std::make_pair((int32_t)0x9344c37dU, slot));
    }
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeObject;
        slot.nativeObject = self.debug;
        values->insert(std::make_pair((int32_t)0x859bf05aU, slot));
    }
}

@end
