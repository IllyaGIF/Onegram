#import "OGPlugins.h"

#if OG_PLUGINS_AVAILABLE

#import <Foundation/Foundation.h>

FOUNDATION_EXPORT NSString *const OGPluginsEventNotification;
FOUNDATION_EXPORT NSString *const OGPluginsEventNameKey;
FOUNDATION_EXPORT NSString *const OGPluginsEventPayloadKey;

@protocol OGPluginHost <NSObject>

- (id)pluginHostPerformRequest:(NSData *)payload account:(NSInteger)account flags:(NSInteger)flags completion:(void (^)(NSData *response, int32_t errorCode, NSString *errorDescription))completion;
- (void)pluginHostCancelRequest:(id)token;
- (NSArray *)pluginHostAccounts;
- (NSDictionary *)pluginHostCachedPeer:(int64_t)dialogId;
- (NSDictionary *)pluginHostCachedMessage:(int32_t)messageId dialogId:(int64_t)dialogId;
- (NSArray *)pluginHostCachedDialogsWithLimit:(int32_t)limit folderId:(int32_t)folderId;
- (id)pluginHostDownload:(NSDictionary *)location toPath:(NSString *)path progress:(void (^)(int64_t loaded, int64_t total))progress completion:(void (^)(NSString *path, NSString *error))completion;
- (void)pluginHostCancelDownload:(id)token;

@end

FOUNDATION_EXPORT void OGPluginsSetHost(id<OGPluginHost> host);
FOUNDATION_EXPORT id<OGPluginHost> OGPluginsHost(void);

#endif
