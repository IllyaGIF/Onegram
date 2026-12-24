#import <Foundation/Foundation.h>

#import "TGStoryRingView.h"

@class TGCollectionMenuController;
@class TGCollectionMenuSection;
@class TGSavedStarGift;

@interface TGProfileMediaSections : NSObject

@property (nonatomic, readonly) int64_t peerId;
@property (nonatomic) bool canPostStories;
@property (nonatomic) bool canReceiveGifts;
@property (nonatomic) bool canManageGifts;
@property (nonatomic) bool loadsActiveStories;
@property (nonatomic) bool showsMediaTab;
@property (nonatomic, copy) void (^mediaPressed)(void);
@property (nonatomic, copy) void (^heightChanged)(void);
@property (nonatomic, copy) void (^contentChanged)(void);
@property (nonatomic, copy) void (^storyRingChanged)(TGStoryRingState state);
@property (nonatomic, copy) void (^pinnedGiftsChanged)(NSArray *pinnedGifts);

@property (nonatomic, strong, readonly) TGCollectionMenuSection *mediaSection;
@property (nonatomic, strong, readonly) NSArray *pinnedGifts;

- (instancetype)initWithPeerId:(int64_t)peerId parentController:(TGCollectionMenuController *)parentController;

- (void)requestIfNeeded;
- (void)reloadStories;
- (void)reloadGifts;
- (void)openSavedGift:(TGSavedStarGift *)savedGift;

- (bool)updateSectionsEnabled:(bool)enabled afterSectionIndex:(NSUInteger)anchorIndex;

- (TGStoryRingState)storyRingState;
- (bool)hasActiveStories;
- (void)openActiveStories;
- (void)postStory;

@end
