#import <Foundation/Foundation.h>

@interface OGMASQUEIdentity : NSObject <NSCoding>

@property (nonatomic, copy) NSString *deviceID;
@property (nonatomic, copy) NSString *accessToken;
@property (nonatomic, copy) NSData *privateKey;
@property (nonatomic, copy) NSData *peerPublicKey;
@property (nonatomic, copy) NSString *endpointV4;
@property (nonatomic, copy) NSString *endpointV6;
@property (nonatomic, copy) NSString *endpointHTTP2V4;
@property (nonatomic, copy) NSString *ipv4Address;
@property (nonatomic, copy) NSString *ipv6Address;

+ (OGMASQUEIdentity *)identityWithEnrollmentData:(NSData *)data
                                        deviceID:(NSString *)deviceID
                                     accessToken:(NSString *)accessToken
                                      privateKey:(NSData *)privateKey
                                           error:(NSError **)error;

- (BOOL)isUsable;

@end
