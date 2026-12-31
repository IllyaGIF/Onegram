#import "TGCollectionMenuController.h"

@class TGBusinessDayDraft;

@interface TGBusinessDayController : TGCollectionMenuController

@property (nonatomic, copy) void (^draftChanged)(TGBusinessDayDraft *draft);

- (instancetype)initWithTitle:(NSString *)title draft:(TGBusinessDayDraft *)draft;

@end
