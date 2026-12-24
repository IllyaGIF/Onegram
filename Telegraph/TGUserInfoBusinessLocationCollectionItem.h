#import "TGUserInfoTextCollectionItem.h"

@class TGBusinessLocation;

@interface TGUserInfoBusinessLocationCollectionItem : TGUserInfoTextCollectionItem

@property (nonatomic) SEL action;
@property (nonatomic, strong) TGBusinessLocation *location;

@end
