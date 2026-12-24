#import <Foundation/Foundation.h>

@class TGActionMediaAttachment;

@interface TGGroupCallServiceMessage : NSObject

+ (bool)isGroupCallAction:(TGActionMediaAttachment *)action;
+ (NSString *)textForAction:(TGActionMediaAttachment *)action authorName:(NSString *)authorName isBroadcastChannel:(bool)isBroadcastChannel invitedNames:(NSArray *)invitedNames invitedSelf:(bool)invitedSelf;

@end
