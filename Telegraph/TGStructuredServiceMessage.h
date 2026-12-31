#import <Foundation/Foundation.h>

@class TGActionMediaAttachment;
@class TGTLDynamicObject;

@interface TGStructuredServiceMessage : NSObject

+ (bool)handlesConstructor:(NSString *)constructor;
+ (void)fillAttachment:(TGActionMediaAttachment *)attachment withAction:(TGTLDynamicObject *)action;

+ (NSString *)textForAction:(TGActionMediaAttachment *)action attachments:(NSArray *)attachments peerId:(int64_t)peerId outgoing:(bool)outgoing authorName:(NSString *)authorName boldRanges:(NSArray **)boldRanges;
+ (NSString *)plainTextForAction:(TGActionMediaAttachment *)action attachments:(NSArray *)attachments peerId:(int64_t)peerId outgoing:(bool)outgoing authorName:(NSString *)authorName;

+ (NSString *)textByRemovingBoldMarkers:(NSString *)markdown ranges:(NSArray **)ranges;

@end
