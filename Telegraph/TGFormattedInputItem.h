#import "TGCollectionItem.h"

@interface TGFormattedInputItem : TGCollectionItem

@property (nonatomic, strong) NSString *placeholder;
@property (nonatomic, strong, readonly) NSString *text;
@property (nonatomic, strong, readonly) NSArray *entities;
@property (nonatomic, readonly) bool edited;
@property (nonatomic) NSUInteger maxLength;
@property (nonatomic, copy) void (^heightChanged)(void);

- (void)setText:(NSString *)text entities:(NSArray *)entities;
- (void)becomeFirstResponder;

@end
