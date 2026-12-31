#import "TGStructuredMediaAttachment.h"

#define TGTodoMediaAttachmentType ((int)0x52c9a7f3)

@class TGTLDynamicObject;

@interface TGTodoItem : NSObject <NSCoding>

@property (nonatomic, readonly) int32_t itemId;
@property (nonatomic, strong, readonly) NSString *text;
@property (nonatomic, strong, readonly) NSArray *entities;

- (instancetype)initWithItemId:(int32_t)itemId text:(NSString *)text entities:(NSArray *)entities;
- (TGTLDynamicObject *)telegraphObject;

@end

@interface TGTodoCompletion : NSObject <NSCoding>

@property (nonatomic, readonly) int32_t itemId;
@property (nonatomic, readonly) int32_t date;
@property (nonatomic, readonly) int64_t peerId;

- (instancetype)initWithItemId:(int32_t)itemId date:(int32_t)date peerId:(int64_t)peerId;

@end

@interface TGTodoMediaAttachment : TGStructuredMediaAttachment

@property (nonatomic, strong, readonly) NSString *title;
@property (nonatomic, strong, readonly) NSArray *titleEntities;
@property (nonatomic, strong, readonly) NSArray *items;
@property (nonatomic, strong, readonly) NSArray *completions;
@property (nonatomic, readonly) bool othersCanAppend;
@property (nonatomic, readonly) bool othersCanComplete;

- (instancetype)initWithTitle:(NSString *)title titleEntities:(NSArray *)titleEntities items:(NSArray *)items completions:(NSArray *)completions othersCanAppend:(bool)othersCanAppend othersCanComplete:(bool)othersCanComplete;
- (instancetype)initWithTelegraphObject:(TGTLDynamicObject *)object;

- (TGTodoItem *)itemWithId:(int32_t)itemId;
- (TGTodoCompletion *)completionForItemId:(int32_t)itemId;
- (int32_t)nextItemId;
- (NSArray *)completerPeerIds;

- (TGTodoMediaAttachment *)attachmentByCompletingItemIds:(NSArray *)completedIds incompletedIds:(NSArray *)incompletedIds peerId:(int64_t)peerId date:(int32_t)date;
- (TGTodoMediaAttachment *)attachmentByAppendingItems:(NSArray *)items;

- (TGTLDynamicObject *)telegraphTodoList;

@end
