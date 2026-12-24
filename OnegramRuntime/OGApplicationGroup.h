#ifndef OGApplicationGroup_h
#define OGApplicationGroup_h

#import <Foundation/Foundation.h>

#ifdef __cplusplus
extern "C" {
#endif

extern NSString *OGApplicationGroupIdentifier(void);
extern NSURL *OGApplicationGroupURL(void);
extern NSURL *OGApplicationGroupDataURL(void);
extern NSString *OGApplicationDataPath(NSSearchPathDirectory directory);

#ifdef __cplusplus
}
#endif

#endif
