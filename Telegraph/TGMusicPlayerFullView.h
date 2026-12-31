#import <UIKit/UIKit.h>
#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponentsContext.h"

@class TGPresentation;

@class TGMusicPlayerItem;

@interface TGMusicPlayerFullView : UIView

@property (nonatomic, copy) void (^versionsPressed)(UIView *, CGRect);
@property (nonatomic, copy) void (^sharePressed)(void);
@property (nonatomic, copy) void (^searchPressed)(NSString *query);
@property (nonatomic, copy) void (^actionsPressed)(void);
@property (nonatomic, copy) void (^dismissed)(void);
@property (nonatomic, copy) void (^itemLongPressed)(TGMusicPlayerItem *item, bool queued);

@property (nonatomic) bool musicTab;
@property (nonatomic, readonly) UIButton *shareButton;
@property (nonatomic, readonly) UIButton *actionsButton;
@property (nonatomic, readonly) TGMusicPlayerItem *currentItem;
@property (nonatomic, assign) UIEdgeInsets safeAreaInset;

- (instancetype)initWithFrame:(CGRect)frame context:(id<LegacyComponentsContext>)context presentation:(TGPresentation *)presentation;

- (void)toggleLyrics;
- (void)toggleQueue;
- (void)presentStyleEditor;
- (void)dismissAnimated:(bool)animated completion:(void (^)(void))completion;

@end
