#import "TGInviteLinkCollectionItem.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../OnegramRuntime/OGRemoteClock.h"

#import "TGInviteLinkCollectionItemView.h"
#import "TGChatInviteLink.h"

@implementation TGInviteLinkCollectionItem

- (instancetype)initWithLink:(TGChatInviteLink *)link selected:(void (^)(TGChatInviteLink *))selected {
    self = [super init];
    if (self != nil) {
        _link = link;
        _selected = [selected copy];
        self.deselectAutomatically = true;
    }
    return self;
}

- (Class)itemViewClass {
    return [TGInviteLinkCollectionItemView class];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize {
    return CGSizeMake(containerSize.width, 58.0f);
}

- (void)bindView:(TGCollectionItemView *)view {
    [super bindView:view];
    
    int32_t time = (int32_t)OGRemoteClockTime();
    UIImage *icon = [TGInviteLinkCollectionItem iconWithColor:[TGInviteLinkCollectionItem colorForState:[TGInviteLinkCollectionItem stateForLink:_link time:time]] diameter:36.0f];
    [(TGInviteLinkCollectionItemView *)view setIcon:icon title:[_link displayTitle] subtitle:[TGInviteLinkCollectionItem statusForLink:_link time:time]];
}

- (void)itemSelected:(id)__unused actionTarget {
    if (_selected != nil)
        _selected(_link);
}

+ (TGInviteLinkCollectionItemState)stateForLink:(TGChatInviteLink *)link time:(int32_t)time {
    if (link.revoked)
        return TGInviteLinkCollectionItemStateRevoked;
    if ([link isExpiredAtTime:time] || [link isExhausted])
        return TGInviteLinkCollectionItemStateExpired;
    if (link.expireDate != 0 && link.expireDate - time < 60 * 60 * 24)
        return TGInviteLinkCollectionItemStateExpiring;
    return TGInviteLinkCollectionItemStateActive;
}

+ (UIColor *)colorForState:(TGInviteLinkCollectionItemState)state {
    switch (state) {
        case TGInviteLinkCollectionItemStateExpiring:
            return UIColorRGB(0xff9500);
        case TGInviteLinkCollectionItemStateExpired:
            return UIColorRGB(0xff3b30);
        case TGInviteLinkCollectionItemStateRevoked:
            return UIColorRGB(0x8e8e93);
        default:
            return UIColorRGB(0x34c759);
    }
}

+ (NSString *)statusForLink:(TGChatInviteLink *)link time:(int32_t)time {
    NSMutableArray *components = [[NSMutableArray alloc] init];
    if (link.usage != 0)
        [components addObject:[effectiveLocalization() getPluralized:@"InviteLink.PeopleJoinedShort" count:link.usage]];
    else if (link.requestNeeded && link.requested != 0)
        [components addObject:[effectiveLocalization() getPluralized:@"InviteLink.PeopleRequestedShort" count:link.requested]];
    else
        [components addObject:TGLocalized(@"InviteLink.PeopleJoinedShortNone")];
    
    if (link.revoked) {
        [components addObject:TGLocalized(@"InviteLink.Revoked")];
    } else if ([link isExpiredAtTime:time]) {
        [components addObject:TGLocalized(@"InviteLink.Expired")];
    } else if ([link isExhausted]) {
        [components addObject:TGLocalized(@"InviteLink.UsageLimitReached")];
    } else {
        if (link.usageLimit != 0)
            [components addObject:[effectiveLocalization() getPluralized:@"InviteLink.PeopleCanJoin" count:link.usageLimit - link.usage]];
        if (link.expireDate != 0)
            [components addObject:[NSString stringWithFormat:TGLocalized(@"InviteLink.ExpiresIn"), [TGInviteLinkCollectionItem durationString:link.expireDate - time]]];
    }
    return [components componentsJoinedByString:@" • "];
}

+ (NSString *)durationString:(int32_t)duration {
    if (duration < 60 * 60)
        return [effectiveLocalization() getPluralized:@"InviteLink.Minutes" count:MAX(1, duration / 60)];
    if (duration < 60 * 60 * 24)
        return [effectiveLocalization() getPluralized:@"InviteLink.Hours" count:duration / (60 * 60)];
    return [effectiveLocalization() getPluralized:@"InviteLink.Days" count:duration / (60 * 60 * 24)];
}

+ (UIImage *)iconWithColor:(UIColor *)color diameter:(CGFloat)diameter {
    static NSMutableDictionary *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        cache = [[NSMutableDictionary alloc] init];
    });
    NSString *key = [NSString stringWithFormat:@"%@_%d", color, (int)diameter];
    UIImage *image = cache[key];
    if (image != nil)
        return image;
    
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(diameter, diameter), false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextFillEllipseInRect(context, CGRectMake(0.0f, 0.0f, diameter, diameter));
    
    CGFloat unit = diameter / 36.0f;
    CGContextTranslateCTM(context, diameter / 2.0f, diameter / 2.0f);
    CGContextRotateCTM(context, (CGFloat)(-M_PI_4));
    CGContextSetStrokeColorWithColor(context, [UIColor whiteColor].CGColor);
    CGContextSetLineWidth(context, 2.4f * unit);
    CGFloat linkWidth = 8.5f * unit;
    CGFloat linkHeight = 13.0f * unit;
    CGFloat offset = 4.6f * unit;
    UIBezierPath *left = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(-linkWidth / 2.0f, -offset - linkHeight / 2.0f, linkWidth, linkHeight) cornerRadius:linkWidth / 2.0f];
    UIBezierPath *right = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(-linkWidth / 2.0f, offset - linkHeight / 2.0f, linkWidth, linkHeight) cornerRadius:linkWidth / 2.0f];
    CGContextAddPath(context, left.CGPath);
    CGContextStrokePath(context);
    CGContextAddPath(context, right.CGPath);
    CGContextStrokePath(context);
    
    image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    if (image != nil)
        cache[key] = image;
    return image;
}

@end
