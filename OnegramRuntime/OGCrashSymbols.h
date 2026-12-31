#ifndef OGCrashSymbols_h
#define OGCrashSymbols_h

#import <Foundation/Foundation.h>

#ifdef __cplusplus
extern "C" {
#endif

NSString *OGCrashTextFromData(NSData *data);
NSString *OGCrashSymbolicatedText(NSString *text);

#ifdef __cplusplus
}
#endif

#endif
