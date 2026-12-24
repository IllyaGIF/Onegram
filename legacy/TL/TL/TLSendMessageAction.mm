#import "TLSendMessageAction.h"

#import "../NSInputStream+TL.h"
#import "../NSOutputStream+TL.h"


@implementation TLSendMessageAction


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

@implementation TLSendMessageAction$sendMessageTypingAction

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x16bf744eU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xa23f8326U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLSendMessageAction$sendMessageTypingAction *instance = [[TLSendMessageAction$sendMessageTypingAction alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLSendMessageAction$sendMessageCancelAction

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xfd5ec8f5U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xff2c7dedU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLSendMessageAction$sendMessageCancelAction *instance = [[TLSendMessageAction$sendMessageCancelAction alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLSendMessageAction$sendMessageRecordVideoAction

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xa187d66fU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xb0361e8eU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLSendMessageAction$sendMessageRecordVideoAction *instance = [[TLSendMessageAction$sendMessageRecordVideoAction alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLSendMessageAction$sendMessageRecordAudioAction

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xd52f73f7U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x79437952U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLSendMessageAction$sendMessageRecordAudioAction *instance = [[TLSendMessageAction$sendMessageRecordAudioAction alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLSendMessageAction$sendMessageGeoLocationAction

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x176f8ba1U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x7d9bdd68U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLSendMessageAction$sendMessageGeoLocationAction *instance = [[TLSendMessageAction$sendMessageGeoLocationAction alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLSendMessageAction$sendMessageChooseContactAction

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x628cbc6fU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xe14f76c0U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLSendMessageAction$sendMessageChooseContactAction *instance = [[TLSendMessageAction$sendMessageChooseContactAction alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLSendMessageAction$sendMessageUploadVideoAction

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xe9763aecU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x7e543f1eU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLSendMessageAction$sendMessageUploadVideoAction *instance = [[TLSendMessageAction$sendMessageUploadVideoAction alloc] init];
    [instance setProgress:metaObject->getInt32((int32_t)0x9c5261bdU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.progress;
        values->insert(std::make_pair((int32_t)0x9c5261bdU, slot));
    }
}

@end

@implementation TLSendMessageAction$sendMessageUploadAudioAction

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xf351d7abU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x18b3b5e7U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLSendMessageAction$sendMessageUploadAudioAction *instance = [[TLSendMessageAction$sendMessageUploadAudioAction alloc] init];
    [instance setProgress:metaObject->getInt32((int32_t)0x9c5261bdU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.progress;
        values->insert(std::make_pair((int32_t)0x9c5261bdU, slot));
    }
}

@end

@implementation TLSendMessageAction$sendMessageUploadDocumentAction

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xaa0cd9e4U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xc9b9e79cU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLSendMessageAction$sendMessageUploadDocumentAction *instance = [[TLSendMessageAction$sendMessageUploadDocumentAction alloc] init];
    [instance setProgress:metaObject->getInt32((int32_t)0x9c5261bdU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.progress;
        values->insert(std::make_pair((int32_t)0x9c5261bdU, slot));
    }
}

@end

@implementation TLSendMessageAction$sendMessageUploadPhotoAction

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xd1d34a26U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x1ccc146bU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLSendMessageAction$sendMessageUploadPhotoAction *instance = [[TLSendMessageAction$sendMessageUploadPhotoAction alloc] init];
    [instance setProgress:metaObject->getInt32((int32_t)0x9c5261bdU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.progress;
        values->insert(std::make_pair((int32_t)0x9c5261bdU, slot));
    }
}

@end

@implementation TLSendMessageAction$sendMessageGamePlayAction

- (int32_t)TLconstructorSignature
{
    return (int32_t)0xdd6a8f48U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xa4acd6c6U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLSendMessageAction$sendMessageGamePlayAction *instance = [[TLSendMessageAction$sendMessageGamePlayAction alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLSendMessageAction$sendMessageGameStopAction

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x15c2c99aU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xb14ab57eU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLSendMessageAction$sendMessageGameStopAction *instance = [[TLSendMessageAction$sendMessageGameStopAction alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLSendMessageAction$sendMessageRecordRoundAction

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x88f27fbcU;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0x6308487aU;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)__unused metaObject
{
    TLSendMessageAction$sendMessageRecordRoundAction *instance = [[TLSendMessageAction$sendMessageRecordRoundAction alloc] init];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)__unused values
{
}

@end

@implementation TLSendMessageAction$sendMessageUploadRoundAction

- (int32_t)TLconstructorSignature
{
    return (int32_t)0x243e1c66U;
}

- (int32_t)TLconstructorName
{
    return (int32_t)0xca170402U;
}

- (id<TLObject>)TLbuildFromMetaObject:(std::tr1::shared_ptr<TLMetaObject>)metaObject
{
    TLSendMessageAction$sendMessageUploadRoundAction *instance = [[TLSendMessageAction$sendMessageUploadRoundAction alloc] init];
    [instance setProgress:metaObject->getInt32((int32_t)0x9c5261bdU)];
    return instance;
}

- (void)TLfillFieldsWithValues:(std::map<int32_t, TLConstructedValue> *)values
{
    {
        TLConstructedValue slot;
        slot.type = TLConstructedValueTypePrimitiveInt32;
        slot.primitive.int32Value = self.progress;
        values->insert(std::make_pair((int32_t)0x9c5261bdU, slot));
    }
}

@end
