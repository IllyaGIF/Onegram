#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

#import "TGAuthSession.h"
#import "TGAppSession.h"

@interface TGAuthSessionListSignals : NSObject

+ (SSignal *)authSessionList;
+ (SSignal *)removeAllOtherSessions;
+ (SSignal *)removeSession:(TGAuthSession *)session;
+ (SSignal *)terminateSessionWithHash:(int64_t)sessionHash;
+ (SSignal *)confirmSessionWithHash:(int64_t)sessionHash;
+ (SSignal *)setAcceptsSecretChats:(bool)accepts sessionHash:(int64_t)sessionHash;
+ (SSignal *)setAcceptsCalls:(bool)accepts sessionHash:(int64_t)sessionHash;
+ (SSignal *)inactiveSessionLifetimeDays;
+ (SSignal *)setInactiveSessionLifetimeDays:(int32_t)days;
+ (NSData *)loginTokenFromQRCode:(NSString *)code;
+ (SSignal *)acceptLoginToken:(NSData *)token;

+ (SSignal *)loggedAppsSessionList;
+ (SSignal *)removeAllAppSessions;
+ (SSignal *)removeAppSession:(TGAppSession *)session;

@end
