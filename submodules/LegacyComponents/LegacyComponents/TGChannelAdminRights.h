#import <Foundation/Foundation.h>

#import "PSCoding.h"

@class TLChannelAdminRights;

typedef enum {
    TGChannelAdminRightsChangeInfo = 1 << 0,
    TGChannelAdminRightsPostMessages = 1 << 1,
    TGChannelAdminRightsEditMessages = 1 << 2,
    TGChannelAdminRightsDeleteMessages = 1 << 3,
    TGChannelAdminRightsBanUsers = 1 << 4,
    TGChannelAdminRightsInviteUsers = 1 << 5,
    TGChannelAdminRightsChangeInviteLink = 1 << 6,
    TGChannelAdminRightsPinMessages = 1 << 7,
    TGChannelAdminRightsAddAdmins = 1 << 9,
    TGChannelAdminRightsAnonymous = 1 << 10,
    TGChannelAdminRightsManageCalls = 1 << 11,
    TGChannelAdminRightsOther = 1 << 12,
    TGChannelAdminRightsManageTopics = 1 << 13,
    TGChannelAdminRightsPostStories = 1 << 14,
    TGChannelAdminRightsEditStories = 1 << 15,
    TGChannelAdminRightsDeleteStories = 1 << 16,
    TGChannelAdminRightsManageDirectMessages = 1 << 17
} TGChannelAdminRightsFlags;

@interface TGChannelAdminRights : NSObject <PSCoding>

@property (nonatomic, readonly) bool canChangeInfo;
@property (nonatomic, readonly) bool canPostMessages;
@property (nonatomic, readonly) bool canEditMessages;
@property (nonatomic, readonly) bool canDeleteMessages;
@property (nonatomic, readonly) bool canBanUsers;
@property (nonatomic, readonly) bool canInviteUsers;
@property (nonatomic, readonly) bool canChangeInviteLink;
@property (nonatomic, readonly) bool canPinMessages;
@property (nonatomic, readonly) bool canAddAdmins;
@property (nonatomic, readonly) bool canManageDirectMessages;
@property (nonatomic, readonly) bool canManageCalls;
@property (nonatomic, readonly) bool isAnonymous;
@property (nonatomic, readonly) bool canManageTopics;
@property (nonatomic, readonly) bool canPostStories;
@property (nonatomic, readonly) bool canEditStories;
@property (nonatomic, readonly) bool canDeleteStories;

- (instancetype)initWithCanChangeInfo:(bool)canChangeInfo canPostMessages:(bool)canPostMessages canEditMessages:(bool)canEditMessages canDeleteMessages:(bool)canDeleteMessages canBanUsers:(bool)canBanUsers canInviteUsers:(bool)canInviteUsers canChangeInviteLink:(bool)canChangeInviteLink canPinMessages:(bool)canPinMessages canAddAdmins:(bool)canAddAdmins canManageDirectMessages:(bool)canManageDirectMessages canManageCalls:(bool)canManageCalls;

- (instancetype)initWithFlags:(int32_t)flags;

- (int32_t)tlFlags;
- (bool)hasFlag:(TGChannelAdminRightsFlags)flag;
- (TGChannelAdminRights *)withFlag:(TGChannelAdminRightsFlags)flag enabled:(bool)enabled;
- (bool)hasAnyRights;
- (int32_t)numberOfRights;

@end
