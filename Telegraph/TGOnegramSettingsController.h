#import "TGCollectionMenuController.h"
#import "TGVariantCollectionItem.h"
#import "TGCheckCollectionItem.h"
#import "../submodules/LegacyComponents/LegacyComponents/ActionStage.h"

@class TGSwitchCollectionItem;
@class TGOnegramSliderCollectionItem;

@interface TGOnegramActionCollectionItem : TGVariantCollectionItem

@property (nonatomic, copy) void (^pressed)(void);
@property (nonatomic, copy) void (^longPressed)(void);

- (instancetype)initWithTitle:(NSString *)title variant:(NSString *)variant pressed:(void (^)(void))pressed;

@end

@interface TGOnegramGroupCheckCollectionItem : TGCheckCollectionItem

@property (nonatomic, copy) void (^pressed)(void);

@end

@interface TGOnegramSettingsController : TGCollectionMenuController <ASWatcher>

@property (nonatomic, copy, readonly) NSString *settingsTitle;

- (instancetype)initWithTitle:(NSString *)title;

- (NSArray *)buildSections;
- (NSArray *)searchableSections;
- (void)rebuild;
- (bool)rebuildsForSettingKey:(NSString *)key;
- (void)settingDidChange:(NSString *)key;

- (bool)focusItemWithLinkAlias:(NSString *)linkAlias;
- (id)linkedItem:(TGCollectionItem *)item alias:(NSString *)alias;
- (id)linkedItem:(TGCollectionItem *)item settingKey:(NSString *)key;

- (TGCollectionMenuSection *)sectionWithHeader:(NSString *)header items:(NSArray *)items footer:(NSString *)footer;
- (TGSwitchCollectionItem *)switchWithTitle:(NSString *)title key:(NSString *)key;
- (TGSwitchCollectionItem *)switchWithTitle:(NSString *)title key:(NSString *)key description:(NSString *)description;
- (TGSwitchCollectionItem *)switchWithTitle:(NSString *)title value:(bool)value toggled:(void (^)(bool value))toggled;
- (NSArray *)switchGroupWithTitle:(NSString *)title alias:(NSString *)alias keys:(NSArray *)keys titles:(NSArray *)titles;
- (TGOnegramActionCollectionItem *)choiceWithTitle:(NSString *)title key:(NSString *)key options:(NSArray *)options;
- (TGOnegramActionCollectionItem *)choiceWithTitle:(NSString *)title key:(NSString *)key options:(NSArray *)options description:(NSString *)description;
- (TGOnegramActionCollectionItem *)actionWithTitle:(NSString *)title variant:(NSString *)variant pressed:(void (^)(void))pressed;
- (TGOnegramActionCollectionItem *)actionWithTitle:(NSString *)title variant:(NSString *)variant description:(NSString *)description pressed:(void (^)(void))pressed;
- (TGOnegramSliderCollectionItem *)sliderWithTitle:(NSString *)title key:(NSString *)key minimumValue:(NSInteger)minimumValue maximumValue:(NSInteger)maximumValue formatter:(NSString *(^)(NSInteger value))formatter;

- (void)pushChoiceWithTitle:(NSString *)title options:(NSArray *)options selectedIndex:(NSInteger)selectedIndex footer:(NSString *)footer completion:(void (^)(NSInteger index))completion;
- (void)pushMultipleChoiceWithTitle:(NSString *)title options:(NSArray *)options selectedIndices:(NSIndexSet *)selectedIndices footer:(NSString *)footer completion:(void (^)(NSIndexSet *indices))completion;
@property (nonatomic, strong, readonly) ASHandle *actionHandle;

- (void)presentPeerPickerWithCompletion:(void (^)(int64_t peerId))completion;
- (NSString *)titleForPeerId:(int64_t)peerId;
- (void)pushTextInputWithTitle:(NSString *)title text:(NSString *)text placeholder:(NSString *)placeholder secure:(bool)secure footer:(NSString *)footer completion:(void (^)(NSString *text))completion;

@end

#ifdef __cplusplus
extern "C" {
#endif

NSString *TGOnegramSettingsLinkForAlias(NSString *alias);

#ifdef __cplusplus
}
#endif
