#import <Foundation/Foundation.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

typedef enum {
    TGCachedPeerReportSpamUnknown = 0,
    TGCachedPeerReportSpamDismissed = 1,
    TGCachedPeerReportSpamShow = 2
} TGCachedPeerReportSpamState;

@interface TGCachedPeerSettings : NSObject <PSCoding>

@property (nonatomic, readonly) TGCachedPeerReportSpamState reportSpamState;
@property (nonatomic, strong, readonly) NSString *phoneCountry;
@property (nonatomic, strong, readonly) NSString *registrationMonth;

- (instancetype)initWithReportSpamState:(TGCachedPeerReportSpamState)reportSpamState;

- (TGCachedPeerSettings *)updateReportSpamState:(TGCachedPeerReportSpamState)reportSpamState;
- (TGCachedPeerSettings *)updatePhoneCountry:(NSString *)phoneCountry registrationMonth:(NSString *)registrationMonth;

@end
