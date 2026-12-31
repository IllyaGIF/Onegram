#import <Foundation/Foundation.h>

#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

#import "TGPrivacyRule.h"

@class AVAsset;
@class TGTLDynamicObject;
@class TGVideoEditAdjustments;

extern NSString *const TGPrivacyRulesUpdatedNotification;
extern NSString *const TGPrivacySettingsInvalidatedNotification;

@interface TGPrivacySignals : NSObject

+ (bool)hasPremium;
+ (void)invalidateFromServer;

+ (TGPrivacyRule *)cachedRuleForKey:(TGPrivacyRuleKey)key;
+ (SSignal *)ruleForKey:(TGPrivacyRuleKey)key;
+ (SSignal *)setRule:(TGPrivacyRule *)rule forKey:(TGPrivacyRuleKey)key;

+ (bool)hasLocalPeerToPeerMode;
+ (TGPrivacyRule *)ruleHonoringLocalPeerToPeerMode:(TGPrivacyRule *)rule;
+ (void)resetLocalPeerToPeerMode;
+ (void)migrateLocalPeerToPeerMode;

+ (TGTLDynamicObject *)cachedGlobalSettings;
+ (SSignal *)globalSettings;
+ (SSignal *)updateGlobalSettings:(void (^)(NSMutableDictionary *fields))update;

+ (SSignal *)accountLifetimeDays;
+ (SSignal *)setAccountLifetimeDays:(int32_t)days;

+ (SSignal *)defaultAutoDeletePeriod;
+ (SSignal *)setDefaultAutoDeletePeriod:(int32_t)period;

+ (SSignal *)passwordState;
+ (SSignal *)sendLoginEmailCode:(NSString *)email;
+ (SSignal *)verifyLoginEmailWithCode:(NSString *)code;

+ (SSignal *)contentSettings;
+ (SSignal *)setSensitiveContentEnabled:(bool)enabled;

+ (SSignal *)selfFullUser;
+ (SSignal *)setPublicPhotoWithImageData:(NSData *)imageData;
+ (SSignal *)setPublicVideoWithAsset:(AVAsset *)asset adjustments:(TGVideoEditAdjustments *)adjustments;
+ (SSignal *)removePublicPhoto;
+ (SSignal *)setBirthdayWithDay:(int32_t)day month:(int32_t)month year:(int32_t)year;

@end
