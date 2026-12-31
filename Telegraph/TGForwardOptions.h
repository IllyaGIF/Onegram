#import <Foundation/Foundation.h>

@class TGMessage;

extern NSString *const TGForwardOptionsContentPropertyKey;

@interface TGForwardOptions : NSObject

@property (nonatomic, readonly) bool hideNames;
@property (nonatomic, readonly) bool hideCaptions;
@property (nonatomic, readonly) int32_t requestFlags;
@property (nonatomic, readonly) int32_t storedValue;

- (instancetype)initWithHideNames:(bool)hideNames hideCaptions:(bool)hideCaptions;
- (instancetype)initWithStoredValue:(int32_t)storedValue;

- (TGForwardOptions *)optionsByTogglingNames;
- (TGForwardOptions *)optionsByTogglingCaptionsWithRemovableNames:(bool)removableNames;

+ (TGForwardOptions *)defaultOptions;
+ (TGForwardOptions *)optionsForMessage:(TGMessage *)message;
+ (NSArray *)messages:(NSArray *)messages withOptions:(TGForwardOptions *)options;

+ (TGMessage *)messageByRemovingCaption:(TGMessage *)message;
+ (bool)canHideNamesOfMessages:(NSArray *)messages toPeerId:(int64_t)peerId;
+ (bool)canHideCaptionsOfMessages:(NSArray *)messages;
+ (bool)hidingNamesRequiresPremiumForMessages:(NSArray *)messages;
+ (NSUInteger)authorCountInMessages:(NSArray *)messages;

@end
