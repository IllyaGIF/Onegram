#import <Foundation/Foundation.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

@class TGConversation;
@class TGBusinessInfo;
@class TGBotVerification;

@interface TGCachedUserGroupsInCommon : NSObject <PSCoding>

@property (nonatomic, strong, readonly) NSArray *groups;

- (instancetype)initWithGroups:(NSArray *)groupList;

@end

@interface TGCachedUserData : NSObject <PSCoding>

@property (nonatomic, strong, readonly) NSString *about;
@property (nonatomic, readonly) int32_t groupsInCommonCount;
@property (nonatomic, strong, readonly) TGCachedUserGroupsInCommon *groupsInCommon;
@property (nonatomic, readonly) bool supportsCalls;
@property (nonatomic, readonly) bool callsPrivate;
@property (nonatomic, strong, readonly) TGBusinessInfo *businessInfo;
@property (nonatomic, strong, readonly) TGBotVerification *botVerification;
@property (nonatomic, readonly) bool copyProtectedBySelf;
@property (nonatomic, readonly) bool copyProtectedByPeer;
@property (nonatomic, readonly) int32_t copyProtectionEnableDate;
@property (nonatomic, strong, readonly) NSString *contactNote;
@property (nonatomic, readonly) bool hasPersonalPhoto;

- (instancetype)initWithAbout:(NSString *)about groupsInCommonCount:(int32_t)groupsInCommonCount groupsInCommon:(TGCachedUserGroupsInCommon *)groupsInCommon supportsCalls:(bool)supportsCalls callsPrivate:(bool)callsPrivate;

- (TGCachedUserData *)updateAbout:(NSString *)about;
- (TGCachedUserData *)updateGroupsInCommon:(TGCachedUserGroupsInCommon *)groupsInCommon;
- (TGCachedUserData *)updateGroupsInCommonCount:(int32_t)groupsInCommonCount;
- (TGCachedUserData *)updateSupportsCalls:(bool)supportsCalls;
- (TGCachedUserData *)updateCallsPrivate:(bool)callsPrivate;
- (TGCachedUserData *)updateBusinessInfo:(TGBusinessInfo *)businessInfo;
- (TGCachedUserData *)updateBotVerification:(TGBotVerification *)botVerification;
- (TGCachedUserData *)updateCopyProtectedBySelf:(bool)copyProtectedBySelf byPeer:(bool)copyProtectedByPeer;
- (TGCachedUserData *)updateCopyProtectionEnableDate:(int32_t)copyProtectionEnableDate;
- (TGCachedUserData *)updateContactNote:(NSString *)contactNote;
- (TGCachedUserData *)updateHasPersonalPhoto:(bool)hasPersonalPhoto;

@end
