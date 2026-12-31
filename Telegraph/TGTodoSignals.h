#import <Foundation/Foundation.h>

@class SSignal;
@class TGMessage;
@class TGTodoMediaAttachment;

@interface TGTodoSignals : NSObject

+ (int32_t)maximumItemCount;
+ (int32_t)maximumTitleLength;
+ (int32_t)maximumItemLength;

+ (bool)canMarkItemsOfTodo:(TGTodoMediaAttachment *)todo authorPeerId:(int64_t)authorPeerId;
+ (bool)canAppendItemsToMessage:(TGMessage *)message;
+ (bool)messageIsForwarded:(TGMessage *)message;
+ (NSString *)shortNameForPeerId:(int64_t)peerId;
+ (NSString *)fullNameForPeerId:(int64_t)peerId;
+ (NSString *)completionTextForDate:(int32_t)date;

+ (SSignal *)toggleItemId:(int32_t)itemId completed:(bool)completed inMessage:(TGMessage *)message;
+ (SSignal *)appendItems:(NSArray *)items toMessage:(TGMessage *)message;
+ (SSignal *)replaceTodo:(TGTodoMediaAttachment *)todo inMessage:(TGMessage *)message;

@end
