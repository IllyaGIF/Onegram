#import <Foundation/Foundation.h>

typedef enum {
    TGExteriaSectionAppearance = 0,
    TGExteriaSectionChatList,
    TGExteriaSectionChats,
    TGExteriaSectionNotifications,
    TGExteriaSectionPrivacy,
    TGExteriaSectionTranslator,
    TGExteriaSectionPowerSaving,
    TGExteriaSectionConnection
} TGExteriaSection;

@interface TGExteriaSettings : NSObject

@property (nonatomic, readonly) NSUInteger unsupportedCount;

+ (void)loadInstalledSettings:(void (^)(TGExteriaSettings *settings))completion;

- (NSIndexSet *)sections;
- (NSUInteger)changeCountInSections:(NSIndexSet *)sections;
- (bool)requiresRestartForSections:(NSIndexSet *)sections;
- (void)applySections:(NSIndexSet *)sections;
- (void)revert;

@end
