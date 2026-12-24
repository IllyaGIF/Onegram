#ifndef OGProcessEntitlements_h
#define OGProcessEntitlements_h

#import <Foundation/Foundation.h>

#ifdef __cplusplus
extern "C" {
#endif

extern bool OGProcessEntitlementsReadable(void);
extern id OGProcessEntitlement(NSString *name);

#ifdef __cplusplus
}
#endif

#endif
