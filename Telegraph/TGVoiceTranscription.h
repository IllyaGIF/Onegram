#import <Foundation/Foundation.h>

@class TLUpdate$updateTranscribedAudio;

typedef enum {
    TGVoiceTranscriptionProviderTelegram = 0,
    TGVoiceTranscriptionProviderService = 1,
    TGVoiceTranscriptionProviderDevice = 2,
    TGVoiceTranscriptionProviderOffline = 3
} TGVoiceTranscriptionProvider;

typedef enum {
    TGVoiceTranscriptionStateLoading = 0,
    TGVoiceTranscriptionStatePending = 1,
    TGVoiceTranscriptionStateCompleted = 2,
    TGVoiceTranscriptionStateFailed = 3
} TGVoiceTranscriptionState;

extern NSString *const TGVoiceTranscriptionDidChangeNotification;
extern NSString *const TGVoiceTranscriptionMessageIdKey;
extern NSString *const TGVoiceTranscriptionPeerIdKey;

@interface TGVoiceTranscriptionEntry : NSObject

@property (nonatomic, readonly) TGVoiceTranscriptionState state;
@property (nonatomic, readonly) bool expanded;
@property (nonatomic, readonly) int64_t transcriptionId;
@property (nonatomic, strong, readonly) NSString *text;
@property (nonatomic, strong, readonly) NSString *errorType;
@property (nonatomic, readonly) int32_t rating;

@end

@interface TGVoiceTranscription : NSObject

+ (bool)isAvailableForMessageId:(int32_t)messageId peerId:(int64_t)peerId;
+ (TGVoiceTranscriptionEntry *)entryForMessageId:(int32_t)messageId peerId:(int64_t)peerId;
+ (NSString *)displayTextForMessageId:(int32_t)messageId peerId:(int64_t)peerId;

+ (void)toggleForMessageId:(int32_t)messageId peerId:(int64_t)peerId accessHash:(int64_t)accessHash;
+ (void)rateMessageId:(int32_t)messageId peerId:(int64_t)peerId accessHash:(int64_t)accessHash good:(bool)good;
+ (void)applyUpdate:(TLUpdate$updateTranscribedAudio *)update;

+ (bool)hasTrialInfo;
+ (int32_t)trialRemainingCount;
+ (int32_t)trialResetDate;

@end
