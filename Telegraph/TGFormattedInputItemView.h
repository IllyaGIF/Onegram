#import "TGCollectionItemView.h"

@interface TGFormattedInputItemView : TGCollectionItemView

@property (nonatomic, strong) NSString *placeholder;
@property (nonatomic) NSUInteger maxLength;
@property (nonatomic, copy) void (^contentEdited)(NSString *text, NSArray *entities);
@property (nonatomic, copy) void (^heightChanged)(CGFloat height);

- (void)setText:(NSString *)text entities:(NSArray *)entities;

@end
