#import <Foundation/Foundation.h>
#include <stdint.h>

@class OGTorBridges;

typedef struct {
    uint16_t port;
    NSUInteger progress;
    uint64_t received;
    uint64_t sent;
    BOOL established;
    char phase[32];
} OGTorStatus;

@interface OGTorRuntime : NSObject
@property (nonatomic, readonly) BOOL bridgeSetupFailed;
@property (nonatomic, readonly) BOOL optionsRejected;
@property (nonatomic, assign) BOOL mobileNetwork;
- (BOOL)resumeWithBridges:(OGTorBridges *)bridges preference:(NSInteger)preference;
- (BOOL)pause;
- (BOOL)readStatus:(OGTorStatus *)status;
- (NSArray *)circuits;
- (NSArray *)firstHopFingerprints;
- (BOOL)newIdentity;
- (NSUInteger)closeUnbuiltCircuits;
@end
