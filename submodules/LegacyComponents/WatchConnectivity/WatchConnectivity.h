#ifndef OG_COMPAT_WATCHCONNECTIVITY_H
#define OG_COMPAT_WATCHCONNECTIVITY_H

#import <Foundation/Foundation.h>

@interface WCSessionFile : NSObject
@property (nonatomic, readonly) NSURL *fileURL;
@property (nonatomic, readonly) NSDictionary *metadata;
@end

@interface WCSessionFileTransfer : NSObject
@end

@protocol WCSessionDelegate <NSObject>
@end

@interface WCSession : NSObject

+ (BOOL)isSupported;
+ (WCSession *)defaultSession;

@property (nonatomic, assign) id<WCSessionDelegate> delegate;
- (void)activateSession;

@property (nonatomic, readonly, getter=isPaired) BOOL paired;
@property (nonatomic, readonly, getter=isWatchAppInstalled) BOOL watchAppInstalled;
@property (nonatomic, readonly, getter=isReachable) BOOL reachable;
@property (nonatomic, readonly) NSURL *watchDirectoryURL;

@property (nonatomic, readonly) NSDictionary *applicationContext;
- (BOOL)updateApplicationContext:(NSDictionary *)applicationContext error:(NSError **)error;

- (void)sendMessageData:(NSData *)data replyHandler:(void (^)(NSData *replyMessageData))replyHandler errorHandler:(void (^)(NSError *error))errorHandler;
- (void)transferUserInfo:(NSDictionary *)userInfo;
- (WCSessionFileTransfer *)transferFile:(NSURL *)file metadata:(NSDictionary *)metadata;

@end

extern NSString *const WCErrorDomain;

typedef NSInteger WCErrorCode;
enum
{
    WCErrorCodeNotReachable = 7007,
    WCErrorCodeDeliveryFailed = 7014
};

#endif
