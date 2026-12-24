#ifndef OG_COMPAT_PUSHKIT_H
#define OG_COMPAT_PUSHKIT_H

#import <Foundation/Foundation.h>

typedef NSString *PKPushType;
static PKPushType const PKPushTypeVoIP = @"PKPushTypeVoIP";

@interface PKPushPayload : NSObject
@property (nonatomic, retain) NSDictionary *dictionaryPayload;
@end

@interface PKPushCredentials : NSObject
@property (nonatomic, retain) NSData *token;
@end

@protocol PKPushRegistryDelegate <NSObject>
@end

@interface PKPushRegistry : NSObject
- (instancetype)initWithQueue:(dispatch_queue_t)queue;
@property (nonatomic, assign) id<PKPushRegistryDelegate> delegate;
@property (nonatomic, copy) NSSet *desiredPushTypes;
@end

#endif
