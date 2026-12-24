#import <Foundation/Foundation.h>

typedef enum {
    TGOnegramContactStatusUnknown = 0,
    TGOnegramContactStatusNone = 1,
    TGOnegramContactStatusContact = 2,
    TGOnegramContactStatusMutual = 3
} TGOnegramContactStatus;

@interface TGOnegramContactStatusStore : NSObject

+ (void)setContact:(bool)contact mutual:(bool)mutual forUserId:(int64_t)userId;
+ (TGOnegramContactStatus)statusForUserId:(int64_t)userId;

@end
