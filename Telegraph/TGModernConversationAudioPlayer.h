/*
 * This is the source code of Telegram for iOS v. 1.1
 * It is licensed under GNU GPL v. 2 or later.
 * You should have received a copy of the license in this archive (see LICENSE).
 *
 * Copyright Peter Iakovlev, 2013.
 */

#import <Foundation/Foundation.h>
#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

#import "TGAudioPlayer.h"

@class TGModernConversationAudioPlayer;
@class TGModernViewInlineMediaContext;
@class OGMediaStream;

@protocol TGModernConversationAudioPlayerDelegate <NSObject>

@optional

- (void)audioPlayerDidPause;
- (void)audioPlayerDidFinish;

@end

@interface TGModernConversationAudioPlayer : NSObject

@property (nonatomic, weak) id<TGModernConversationAudioPlayerDelegate> delegate;
@property (nonatomic, strong) SQueue *queue;
@property (nonatomic, readonly) TGAudioPlayer *audioPlayer;
@property (nonatomic, strong, readonly) OGMediaStream *stream;

- (instancetype)initWithFilePath:(NSString *)filePath music:(bool)music controlAudioSession:(bool)controlAudioSession;
- (instancetype)initWithStream:(OGMediaStream *)stream pathExtension:(NSString *)pathExtension duration:(NSTimeInterval)duration music:(bool)music controlAudioSession:(bool)controlAudioSession;
- (bool)isStreaming;

- (TGModernViewInlineMediaContext *)inlineMediaContext;

- (void)play;
- (void)playFromSeconds:(NSTimeInterval)seconds;
- (void)play:(float)playbackPosition;
- (void)pause;
- (void)pause:(void (^)())completion;
- (void)stop;
- (bool)switchToFilePath:(NSString *)filePath;
- (bool)preloadFollowingFilePath:(NSString *)filePath;

- (void)setRate:(CGFloat)rate;
- (void)fadeFromVolume:(float)startVolume toVolume:(float)endVolume duration:(NSTimeInterval)duration;

- (float)playbackPosition;
- (float)playbackPositionSync:(bool)sync;
- (NSTimeInterval)absolutePlaybackPosition;
- (NSTimeInterval)duration;
- (bool)isPaused;
- (bool)isPlaybackFinished;

@end
