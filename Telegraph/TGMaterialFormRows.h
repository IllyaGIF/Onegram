#import <UIKit/UIKit.h>

@class TGCollectionItem;

static NSString *const TGMaterialFormRowKey = @"key";
static NSString *const TGMaterialFormRowKind = @"kind";
static NSString *const TGMaterialFormRowCard = @"card";
static NSString *const TGMaterialFormRowGap = @"gap";
static NSString *const TGMaterialFormRowFirst = @"first";
static NSString *const TGMaterialFormRowLast = @"last";
static NSString *const TGMaterialFormRowSection = @"section";
static NSString *const TGMaterialFormRowMovable = @"movable";
static NSString *const TGMaterialFormRowRemovable = @"removable";
static NSString *const TGMaterialFormRowContentHeight = @"contentHeight";

static NSString *const TGMaterialFormKindNative = @"native";
static NSString *const TGMaterialFormKindProfile = @"profile";
static NSString *const TGMaterialFormKindActions = @"actions";
static NSString *const TGMaterialFormKindHeader = @"header";
static NSString *const TGMaterialFormKindComment = @"comment";

@interface TGMaterialFormRows : NSObject

+ (NSDictionary *)defaults;
+ (NSMutableDictionary *)rowForItem:(TGCollectionItem *)item;
+ (NSMutableDictionary *)rowForPeer:(id)peer key:(NSString *)key;
+ (NSDictionary *)appearanceForPeerId:(int64_t)peerId titleParts:(NSArray *)titleParts;
+ (void)groupRows:(NSArray *)rows;

+ (void)selectItem:(TGCollectionItem *)item target:(id)target;
+ (void)toggleItem:(TGCollectionItem *)item;
+ (void)removeItem:(TGCollectionItem *)item;
+ (void)performAccessoryForItem:(TGCollectionItem *)item;
+ (void)performAction:(NSString *)action forItem:(TGCollectionItem *)item;
+ (void)tapAvatarOfItem:(TGCollectionItem *)item target:(id)target;
+ (UIView *)avatarViewOfItem:(TGCollectionItem *)item;
+ (UIView *)viewOfAction:(NSString *)action forItem:(TGCollectionItem *)item;
+ (void)adjustItem:(TGCollectionItem *)item value:(NSInteger)value finished:(bool)finished;
+ (void)openLink:(NSString *)link forItem:(TGCollectionItem *)item held:(bool)held;
+ (NSArray *)menuActionsForItem:(TGCollectionItem *)item;
+ (void)performMenuAction:(NSString *)action forItem:(TGCollectionItem *)item;

@end
