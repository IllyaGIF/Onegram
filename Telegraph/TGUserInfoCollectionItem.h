/*
 * This is the source code of Telegram for iOS v. 1.1
 * It is licensed under GNU GPL v. 2 or later.
 * You should have received a copy of the license in this archive (see LICENSE).
 *
 * Copyright Peter Iakovlev, 2013.
 */

#import "TGCollectionItem.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "../submodules/LegacyComponents/LegacyComponents/ASWatcher.h"

@class TGDocumentMediaAttachment;

@interface TGUserInfoCollectionItem : TGCollectionItem <ASWatcher>

@property (nonatomic, strong) ASHandle *actionHandle;
@property (nonatomic, strong) ASHandle *interfaceHandle;

@property (nonatomic) bool automaticallyManageUserPresence;
@property (nonatomic) bool useRealName;
@property (nonatomic) bool disableAvatar;
@property (nonatomic) bool disableAvatarPlaceholder;
@property (nonatomic) bool showCall;
@property (nonatomic) CGFloat additinalHeight;
@property (nonatomic) CGSize avatarOffset;
@property (nonatomic) CGSize nameOffset;
@property (nonatomic, strong) NSString *customStatus;
@property (nonatomic) bool multilineName;
@property (nonatomic, strong) TGDocumentMediaAttachment *profileMusicDocument;
@property (nonatomic, strong) NSString *phoneNumber;
@property (nonatomic, strong) NSString *username;
@property (nonatomic, strong) NSString *about;
@property (nonatomic) CGFloat brandedDetailsTextScale;
@property (nonatomic) bool modernSubtitleShowsContactDetails;
@property (nonatomic) int storyRingState;
@property (nonatomic, strong) UIColor *modernHeaderColor;
@property (nonatomic, strong) NSNumber *starsRatingLevel;
@property (nonatomic, strong) NSNumber *walletBalance;
@property (nonatomic, strong) NSArray *pinnedGifts;

@property (nonatomic, strong, readonly) TGUser *user;
@property (nonatomic, readonly) bool editing;
@property (nonatomic, strong, readonly) UIImage *updatingAvatar;

- (NSString *)currentFirstName;
- (NSString *)currentLastName;
- (NSString *)currentStatus:(bool *)active;
- (void)setUser:(TGUser *)user animated:(bool)animated;
- (void)setEditing:(bool)editing animated:(bool)animated;

- (void)setUpdatingFirstName:(NSString *)updatingFirstName updatingLastName:(NSString *)updatingLastName;

- (void)setUpdatingAvatar:(UIImage *)updatingAvatar hasUpdatingAvatar:(bool)hasUpdatingAvatar;
- (void)resetUpdatingAvatar:(NSString *)url;

- (void)setHasUpdatingAvatar:(bool)hasUpdatingAvatar;
- (bool)hasUpdatingAvatar;

- (void)updateTimestamp;

- (void)setAvatarHidden:(bool)hidden animated:(bool)animated;
- (id)visibleAvatarView;
- (id)avatarView;
- (UIView *)walletBalanceView;
- (void)makeNameFieldFirstResponder;
- (void)copyUpdatingAvatarToCacheWithUri:(NSString *)uri;
- (NSString *)editingFirstName;
- (NSString *)editingLastName;

@end
