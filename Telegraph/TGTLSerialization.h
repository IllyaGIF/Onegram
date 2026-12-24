/*
 * This is the source code of Telegram for iOS v. 1.1
 * It is licensed under GNU GPL v. 2 or later.
 * You should have received a copy of the license in this archive (see LICENSE).
 *
 * Copyright Peter Iakovlev, 2013.
 */

#import "../submodules/MtProtoKit/MTProtoKit/MTSerialization.h"

#import "TL/TLMetaScheme.h"

@interface TGTLSerialization : NSObject <MTSerialization>

@property (nonatomic) NSInteger pluginAccount;

+ (NSData *)serializeMessage:(id)message;
+ (id)parseObject:(NSData *)data;
+ (bool)isPluginProtectedObject:(id)object;
+ (bool)isPluginProtectedPayload:(NSData *)data;
+ (id)parseResponse:(NSData *)data request:(TLMetaRpc *)request;
+ (NSArray *)parseProfileSavedMusicResponse:(NSData *)data;

@end
