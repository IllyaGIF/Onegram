#import <Foundation/Foundation.h>

typedef enum {
    TGOnegramOfflineSpeechModelStateNotInstalled = 0,
    TGOnegramOfflineSpeechModelStateDownloading = 1,
    TGOnegramOfflineSpeechModelStateInstalled = 2
} TGOnegramOfflineSpeechModelState;

extern NSString *const TGOnegramOfflineSpeechModelDidChangeNotification;

@interface TGOnegramOfflineSpeech : NSObject

+ (instancetype)sharedInstance;

- (bool)deviceSupported;
- (TGOnegramOfflineSpeechModelState)modelState;
- (float)downloadProgress;
- (uint64_t)modelDownloadSize;
- (NSString *)lastDownloadErrorType;
- (NSString *)modelLocaleIdentifier;

- (void)downloadModel;
- (void)cancelDownload;
- (void)removeModel;

- (void)recognizeFileAtPath:(NSString *)path completion:(void (^)(NSString *text, NSString *errorType))completion;

@end
