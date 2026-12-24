#import "TGChatInviteLink.h"

#import "TL/TLMetaScheme.h"

@implementation TGChatInviteLink

- (instancetype)initWithTL:(TLExportedChatInvite *)invite {
    if (![invite isKindOfClass:[TLExportedChatInvite$chatInviteExported class]])
        return nil;
    self = [super init];
    if (self != nil) {
        TLExportedChatInvite$chatInviteExported *exported = (TLExportedChatInvite$chatInviteExported *)invite;
        _link = exported.link;
        _title = exported.title;
        _adminId = exported.admin_id;
        _date = exported.date;
        _startDate = exported.start_date;
        _expireDate = exported.expire_date;
        _usageLimit = exported.usage_limit;
        _usage = exported.usage;
        _requested = exported.requested;
        _subscriptionExpired = exported.subscription_expired;
        _revoked = (exported.flags & (1 << 0)) != 0;
        _permanent = (exported.flags & (1 << 5)) != 0;
        _requestNeeded = (exported.flags & (1 << 6)) != 0;
        if ([exported.subscription_pricing isKindOfClass:[TLStarsSubscriptionPricing$starsSubscriptionPricing class]]) {
            _subscriptionPeriod = exported.subscription_pricing.period;
            _subscriptionAmount = exported.subscription_pricing.amount;
        }
    }
    return self;
}

- (bool)isExpiredAtTime:(int32_t)time {
    return _expireDate != 0 && _expireDate <= time;
}

- (bool)isExhausted {
    return _usageLimit != 0 && _usage >= _usageLimit;
}

- (bool)isActiveAtTime:(int32_t)time {
    return !_revoked && ![self isExpiredAtTime:time] && ![self isExhausted];
}

- (NSString *)displayTitle {
    if (_title.length != 0)
        return _title;
    NSString *link = _link;
    for (NSString *prefix in @[@"https://", @"http://"]) {
        if ([link hasPrefix:prefix]) {
            link = [link substringFromIndex:prefix.length];
            break;
        }
    }
    return link;
}

- (BOOL)isEqual:(id)object {
    return [object isKindOfClass:[TGChatInviteLink class]] && [((TGChatInviteLink *)object).link isEqualToString:_link];
}

- (NSUInteger)hash {
    return _link.hash;
}

@end

@implementation TGChatInviteImporter

- (instancetype)initWithTL:(TLChatInviteImporter *)importer {
    self = [super init];
    if (self != nil) {
        _userId = importer.user_id;
        _date = importer.date;
        _about = importer.about;
        _approvedBy = importer.approved_by;
        _requested = (importer.flags & (1 << 0)) != 0;
        _viaChatlist = (importer.flags & (1 << 3)) != 0;
    }
    return self;
}

@end

@implementation TGChatInviteAdmin

- (instancetype)initWithAdminId:(int64_t)adminId invitesCount:(int32_t)invitesCount revokedInvitesCount:(int32_t)revokedInvitesCount {
    self = [super init];
    if (self != nil) {
        _adminId = adminId;
        _invitesCount = invitesCount;
        _revokedInvitesCount = revokedInvitesCount;
    }
    return self;
}

@end
