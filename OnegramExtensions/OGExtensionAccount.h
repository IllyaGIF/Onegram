#import <Foundation/Foundation.h>

@class MTApiEnvironment;
@class MTDatacenterAuthInfo;
@class OGExtensionPeer;

@interface OGExtensionAccount : NSObject

@property (nonatomic, readonly) int64_t userId;
@property (nonatomic, readonly) NSInteger datacenterId;
@property (nonatomic, readonly) bool isTestingEnvironment;
@property (nonatomic, readonly) bool requiresTunnel;
@property (nonatomic, strong, readonly) MTDatacenterAuthInfo *authInfo;
@property (nonatomic, strong, readonly) NSDictionary *addressSets;
@property (nonatomic, strong, readonly) MTApiEnvironment *apiEnvironment;
@property (nonatomic, strong, readonly) NSArray *webSocketDomains;
@property (nonatomic, strong, readonly) NSArray *dialogs;
@property (nonatomic, strong, readonly) NSArray *contacts;

- (OGExtensionPeer *)userWithId:(int64_t)userId;

@end

@interface OGExtensionAuthorization : NSObject

@property (nonatomic, readonly) bool isProtected;
@property (nonatomic, readonly) bool usesSimplePasscode;

+ (instancetype)storedAuthorization;

- (OGExtensionAccount *)accountWithPasscode:(NSString *)passcode;

@end
