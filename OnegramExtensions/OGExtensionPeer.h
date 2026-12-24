#import <Foundation/Foundation.h>

@class MTBuffer;

@interface OGExtensionPeer : NSObject

@property (nonatomic, readonly) int64_t peerId;
@property (nonatomic, readonly) int64_t accessHash;
@property (nonatomic, readonly) bool isSelf;
@property (nonatomic, readonly) bool isUser;
@property (nonatomic, strong, readonly) NSString *title;
@property (nonatomic, strong, readonly) NSString *phoneNumber;
@property (nonatomic, strong, readonly) NSData *avatarData;

+ (instancetype)selfPeerWithUserId:(int64_t)userId title:(NSString *)title;
+ (NSArray *)peersFromSnapshotEntries:(NSArray *)entries;

- (bool)matchesQuery:(NSString *)query;
- (bool)matchesPhoneNumber:(NSString *)phoneNumber;
- (NSUInteger)colorIndex;
- (NSString *)initials;
- (void)appendInputPeerToBuffer:(MTBuffer *)buffer;

@end
