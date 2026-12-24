#import <Foundation/Foundation.h>

@interface TGOnegramSpeechRecognizer : NSObject

+ (bool)deviceRecognitionAvailable;
+ (NSArray *)supportedLocaleIdentifiers;
+ (bool)onDeviceRecognitionSupportedForLocaleIdentifier:(NSString *)localeIdentifier;
+ (void)recognizeFileAtPath:(NSString *)path localeIdentifier:(NSString *)localeIdentifier requireOnDevice:(bool)requireOnDevice completion:(void (^)(NSString *text, NSString *errorType))completion;

@end
