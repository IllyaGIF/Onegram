#import "TGCollectionItem.h"

@class TGUser;

@interface TGUserSubtitleCollectionItem : TGCollectionItem

@property (nonatomic, strong) TGUser *user;
@property (nonatomic, strong) NSString *subtitle;
@property (nonatomic, strong) NSString *comment;
@property (nonatomic) bool showsDisclosure;
@property (nonatomic, copy) void (^selected)(TGUserSubtitleCollectionItem *item);

- (instancetype)initWithUser:(TGUser *)user subtitle:(NSString *)subtitle selected:(void (^)(TGUserSubtitleCollectionItem *item))selected;

@end
