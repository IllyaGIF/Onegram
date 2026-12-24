#import "TGCollectionMenuController.h"

@interface TGVLESSServersController : TGCollectionMenuController

@property (nonatomic) bool enablesVLESSAfterAddingServers;
@property (nonatomic, copy) void (^dismissed)(void);

- (instancetype)initModal:(bool)modal;

+ (NSString *)selectedServerTitle;

@end
