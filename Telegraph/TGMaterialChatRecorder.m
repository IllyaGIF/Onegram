#import "TGMaterialChatRecorder.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponentsGlobals.h"

#import "TGAudioRecorder.h"
#import "TGCustomAlertView.h"
#import "TGGenericModernConversationCompanion.h"
#import "TGMusicPlayer.h"
#import "TGOnegramSettings.h"
#import "TGTelegraph.h"

@interface TGMaterialChatRecorder () <TGAudioRecorderDelegate>
{
    TGGenericModernConversationCompanion *_companion;
    TGAudioRecorder *_recorder;
    NSUInteger _session;
    bool _active;
}

@end

@implementation TGMaterialChatRecorder

- (instancetype)initWithCompanion:(TGGenericModernConversationCompanion *)companion
{
    self = [super init];
    if (self != nil)
        _companion = companion;
    return self;
}

- (void)dealloc
{
    _recorder.delegate = nil;
    [_recorder cancel];
    if (_recorder != nil)
        [[UIApplication sharedApplication] setIdleTimerDisabled:false];
}

- (bool)isActive
{
    return _active;
}

- (void)start
{
    if (_active || ![[[LegacyComponentsGlobals provider] accessChecker] checkMicrophoneAuthorizationStatusForIntent:TGMicrophoneAccessIntentVoice alertDismissCompletion:nil])
        return;
    _active = true;
    NSUInteger session = ++_session;
    __weak TGMaterialChatRecorder *weakSelf = self;
    [TGTelegraphInstance.musicPlayer prepareForRecording:^
    {
        TGDispatchOnMainThread(^
        {
            [weakSelf startSession:session];
        });
    }];
}

- (void)startSession:(NSUInteger)session
{
    if (!_active || session != _session || _recorder != nil)
        return;
    TGAudioRecorder *recorder = [[TGAudioRecorder alloc] initWithFileEncryption:[_companion encryptUploads]];
    _recorder = recorder;
    recorder.delegate = self;
    __weak TGMaterialChatRecorder *weakSelf = self;
    recorder.micLevel = ^(CGFloat level)
    {
        TGDispatchOnMainThread(^
        {
            __strong TGMaterialChatRecorder *strongSelf = weakSelf;
            if (strongSelf != nil && strongSelf->_session == session && strongSelf->_active && strongSelf->_levelChanged != nil)
                strongSelf->_levelChanged(level);
        });
    };
    recorder.pauseRecording = ^
    {
        TGDispatchOnMainThread(^
        {
            __strong TGMaterialChatRecorder *strongSelf = weakSelf;
            if (strongSelf != nil && strongSelf->_session == session && strongSelf->_active && strongSelf->_interrupted != nil)
                strongSelf->_interrupted();
        });
    };
    recorder.requestActivityHolder = ^id
    {
        __strong TGMaterialChatRecorder *strongSelf = weakSelf;
        return [strongSelf->_companion acquireAudioRecordingActivityHolder];
    };
    [recorder startWithSpeaker:false completion:nil];
    [[UIApplication sharedApplication] setIdleTimerDisabled:true];
}

- (void)audioRecorderDidStartRecording:(TGAudioRecorder *)audioRecorder
{
    TGDispatchOnMainThread(^
    {
        if (audioRecorder == _recorder && _activityChanged != nil)
            _activityChanged(true);
    });
}

- (TGAudioRecorder *)takeRecorder
{
    TGAudioRecorder *recorder = _recorder;
    recorder.delegate = nil;
    _recorder = nil;
    _active = false;
    _session++;
    [[UIApplication sharedApplication] setIdleTimerDisabled:false];
    if (_activityChanged != nil)
        _activityChanged(false);
    return recorder;
}

- (void)cancel
{
    if (_active)
        [[self takeRecorder] cancel];
}

- (void)finishWithReplyToMessageId:(int32_t)replyToMessageId confirms:(bool)confirms completion:(void (^)(void))completion
{
    if (!_active)
        return;
    TGAudioRecorder *recorder = [self takeRecorder];
    if (recorder == nil)
    {
        if (_tooShort != nil)
            _tooShort();
        return;
    }
    __weak TGMaterialChatRecorder *weakSelf = self;
    [recorder finish:^(TGDataItem *dataItem, NSTimeInterval duration, TGLiveUploadActorData *liveData, TGAudioWaveform *waveform)
    {
        TGDispatchOnMainThread(^
        {
            __strong TGMaterialChatRecorder *strongSelf = weakSelf;
            if (strongSelf == nil)
                return;
            if (dataItem == nil)
            {
                if (strongSelf->_tooShort != nil)
                    strongSelf->_tooShort();
                return;
            }
            void (^send)(void) = ^
            {
                [strongSelf->_companion controllerWantsToSendLocalAudioWithDataItem:dataItem duration:duration liveData:liveData waveform:waveform messageLifetime:0 asReplyToMessageId:replyToMessageId botReplyMarkup:nil];
                if (completion != nil)
                    completion();
            };
            if (!confirms && ![TGOnegramSettings boolForKey:TGOnegramSettingConfirmVoiceMessages])
            {
                send();
                return;
            }
            [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"Material.ConfirmVoiceMessage") cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"OnegramConfirm.Send") completionBlock:^(bool okButtonPressed)
            {
                if (okButtonPressed)
                    send();
            }];
        });
    }];
}

@end
