#import "TLRPCmessages_getPeerDialogs.h"
#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"

#import "TLmessages_PeerDialogs.h"

@implementation TLRPCmessages_getPeerDialogs

- (int)layerVersion
{
    return 52;
}

- (int)impliedResponseSignature
{
    return (int)0x3371c354U;
}

- (Class)responseClass
{
    return [TLmessages_PeerDialogs class];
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

@implementation TLRPCmessages_getPeerDialogs$messages_getPeerDialogs

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xe470bcfdU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x5b786ef7U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLRPCmessages_getPeerDialogs$messages_getPeerDialogs *instance = [[TLRPCmessages_getPeerDialogs$messages_getPeerDialogs alloc] init];
    [instance setPeers:metaObject->getArray((int32_t)0x7cd8de36U)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypeVector;
        slot.nativeObject = self.peers;
        values->insert(std::make_pair((int32_t)0x7cd8de36U, slot));
    }
}

@end
