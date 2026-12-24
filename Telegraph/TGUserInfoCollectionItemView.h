/*
 * This is the source code of Telegram for iOS v. 1.1
 * It is licensed under GNU GPL v. 2 or later.
 * You should have received a copy of the license in this archive (see LICENSE).
 *
 * Copyright Peter Iakovlev, 2013.
 */

#import "TGCollectionItemView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "../submodules/LegacyComponents/LegacyComponents/ASWatcher.h"

@class TGDocumentMediaAttachment;

@interface TGUserInfoCollectionItemView : TGCollectionItemView

@property (nonatomic) bool isVerified;
@property (nonatomic) bool hasPremium;
@property (nonatomic) int64_t emojiStatusId;
@property (nonatomic, strong) NSDictionary *customProperties;

@property (nonatomic, strong) ASHandle *itemHandle;

- (void)setEditing:(bool)editing animated:(bool)animated;
- (void)setStatus:(NSString *)status active:(bool)active;

- (void)setFirstName:(NSString *)firstName lastName:(NSString *)lastName uidForPlaceholderCalculation:(int64_t)uidForPlaceholderCalculation;
- (void)setAvatarUri:(NSString *)avatarUri animated:(bool)animated synchronous:(bool)synchronous;
- (void)setAvatarImage:(UIImage *)avatarImage animated:(bool)animated;
- (void)setUpdatingAvatar:(bool)updatingAvatar animated:(bool)animated;
- (void)setDisableAvatarPlaceholder:(bool)disable;
- (void)setAvatarOffset:(CGSize)avatarOffset;
- (void)setNameOffset:(CGSize)nameOffset;
- (void)setShowCall:(bool)showCall;
- (void)setShowDisclosureIndicator:(bool)show;
- (void)setShowCameraIcon:(bool)show;

- (void)setMultilineName:(bool)multilineName;
- (void)setProfileMusicDocument:(TGDocumentMediaAttachment *)document;

- (void)setPhoneNumber:(NSString *)phoneNumber;
- (void)setUsername:(NSString *)username;
- (void)setAbout:(NSString *)about;
- (void)setBrandedDetailsTextScale:(CGFloat)scale;
- (void)setModernSubtitleShowsContactDetails:(bool)showsContactDetails;
- (void)setStoryRingState:(int)storyRingState;
- (void)setModernHeaderColor:(UIColor *)modernHeaderColor;
- (void)setStarsRatingLevel:(NSNumber *)starsRatingLevel;
- (void)setWalletBalance:(NSNumber *)walletBalance;
- (void)setPinnedGifts:(NSArray *)pinnedGifts;

- (void)setAvatarHidden:(bool)hidden animated:(bool)animated;
- (id)avatarView;
- (UIView *)walletBalanceView;
- (void)makeNameFieldFirstResponder;

- (void)copyPhoneNumber:(id)sender;
- (void)copyUsername:(id)sender;

@end

NSString *TGIOS6ProfileMusicTitle(TGDocumentMediaAttachment *document);
