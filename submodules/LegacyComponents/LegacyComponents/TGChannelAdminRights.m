#import "TGChannelAdminRights.h"

#import "PSKeyValueCoder.h"

@interface TGChannelAdminRights () {
    int32_t _flags;
}

@end

@implementation TGChannelAdminRights

- (instancetype)initWithCanChangeInfo:(bool)canChangeInfo canPostMessages:(bool)canPostMessages canEditMessages:(bool)canEditMessages canDeleteMessages:(bool)canDeleteMessages canBanUsers:(bool)canBanUsers canInviteUsers:(bool)canInviteUsers canChangeInviteLink:(bool)canChangeInviteLink canPinMessages:(bool)canPinMessages canAddAdmins:(bool)canAddAdmins canManageDirectMessages:(bool)canManageDirectMessages canManageCalls:(bool)canManageCalls {
    int32_t flags = 0;
    if (canChangeInfo) {
        flags |= TGChannelAdminRightsChangeInfo;
    }
    if (canPostMessages) {
        flags |= TGChannelAdminRightsPostMessages;
    }
    if (canEditMessages) {
        flags |= TGChannelAdminRightsEditMessages;
    }
    if (canDeleteMessages) {
        flags |= TGChannelAdminRightsDeleteMessages;
    }
    if (canBanUsers) {
        flags |= TGChannelAdminRightsBanUsers;
    }
    if (canInviteUsers) {
        flags |= TGChannelAdminRightsInviteUsers;
    }
    if (canChangeInviteLink) {
        flags |= TGChannelAdminRightsChangeInviteLink;
    }
    if (canPinMessages) {
        flags |= TGChannelAdminRightsPinMessages;
    }
    if (canAddAdmins) {
        flags |= TGChannelAdminRightsAddAdmins;
    }
    if (canManageCalls) {
        flags |= TGChannelAdminRightsManageCalls;
    }
    if (canManageDirectMessages) {
        flags |= TGChannelAdminRightsManageDirectMessages;
    }
    return [self initWithFlags:flags];
}

- (instancetype)initWithFlags:(int32_t)flags {
    self = [super init];
    if (self != nil) {
        _flags = flags;
    }
    return self;
}

- (bool)canChangeInfo {
    return (_flags & TGChannelAdminRightsChangeInfo) != 0;
}

- (bool)canPostMessages {
    return (_flags & TGChannelAdminRightsPostMessages) != 0;
}

- (bool)canEditMessages {
    return (_flags & TGChannelAdminRightsEditMessages) != 0;
}

- (bool)canDeleteMessages {
    return (_flags & TGChannelAdminRightsDeleteMessages) != 0;
}

- (bool)canBanUsers {
    return (_flags & TGChannelAdminRightsBanUsers) != 0;
}

- (bool)canInviteUsers {
    return (_flags & TGChannelAdminRightsInviteUsers) != 0;
}

- (bool)canChangeInviteLink {
    return (_flags & TGChannelAdminRightsChangeInviteLink) != 0;
}

- (bool)canPinMessages {
    return (_flags & TGChannelAdminRightsPinMessages) != 0;
}

- (bool)canAddAdmins {
    return (_flags & TGChannelAdminRightsAddAdmins) != 0;
}

- (bool)canManageDirectMessages {
    return (_flags & TGChannelAdminRightsManageDirectMessages) != 0;
}

- (bool)canManageCalls {
    return (_flags & TGChannelAdminRightsManageCalls) != 0;
}

- (bool)isAnonymous {
    return (_flags & TGChannelAdminRightsAnonymous) != 0;
}

- (bool)canManageTopics {
    return (_flags & TGChannelAdminRightsManageTopics) != 0;
}

- (bool)canPostStories {
    return (_flags & TGChannelAdminRightsPostStories) != 0;
}

- (bool)canEditStories {
    return (_flags & TGChannelAdminRightsEditStories) != 0;
}

- (bool)canDeleteStories {
    return (_flags & TGChannelAdminRightsDeleteStories) != 0;
}

- (int32_t)tlFlags {
    return _flags;
}

- (bool)hasFlag:(TGChannelAdminRightsFlags)flag {
    return (_flags & flag) != 0;
}

- (TGChannelAdminRights *)withFlag:(TGChannelAdminRightsFlags)flag enabled:(bool)enabled {
    return [[TGChannelAdminRights alloc] initWithFlags:enabled ? (_flags | flag) : (_flags & ~flag)];
}

- (bool)hasAnyRights {
    return _flags != 0;
}

- (int32_t)numberOfRights {
    uint32_t flags = (uint32_t)_flags;
    int32_t count = 0;
    while (flags != 0) {
        if ((flags & 1) != 0) {
            count++;
        }
        flags = flags >> 1;
    }
    return count;
}

- (instancetype)initWithKeyValueCoder:(PSKeyValueCoder *)coder {
    return [self initWithFlags:[coder decodeInt32ForCKey:"f"]];
}

- (void)encodeWithKeyValueCoder:(PSKeyValueCoder *)coder {
    [coder encodeInt32:_flags forCKey:"f"];
}

- (BOOL)isEqual:(id)object {
    if (![object isKindOfClass:[TGChannelAdminRights class]]) {
        return false;
    }
    TGChannelAdminRights *other = object;
    return _flags == [other tlFlags];
}

- (NSUInteger)hash {
    return (NSUInteger)_flags;
}

@end
