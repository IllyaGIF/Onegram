#import <UIKit/UIKit.h>

typedef NS_ENUM(int32_t, TGVoiceChatParticipantIcon) {
    TGVoiceChatParticipantIconMicrophone = 0,
    TGVoiceChatParticipantIconWantsToSpeak = 1,
    TGVoiceChatParticipantIconInvited = 2
};

@interface TGVoiceChatParticipantItem : NSObject

@property (nonatomic) int64_t peerId;
@property (nonatomic, strong) NSString *title;
@property (nonatomic, strong) NSString *firstName;
@property (nonatomic, strong) NSString *lastName;
@property (nonatomic, strong) NSString *avatarUrl;
@property (nonatomic) bool isUser;
@property (nonatomic, strong) NSString *status;
@property (nonatomic, strong) UIColor *statusColor;
@property (nonatomic) TGVoiceChatParticipantIcon icon;
@property (nonatomic) bool microphoneMuted;
@property (nonatomic, strong) UIColor *microphoneColor;
@property (nonatomic, strong) UIColor *wavesColor;

- (bool)isEqualToItem:(TGVoiceChatParticipantItem *)item;

@end

@interface TGVoiceChatParticipantCell : UITableViewCell

@property (nonatomic, strong, readonly) TGVoiceChatParticipantItem *item;
@property (nonatomic) bool showsSeparator;

- (void)setItem:(TGVoiceChatParticipantItem *)item animated:(bool)animated;
- (void)updateAudioLevel:(CGFloat)level;
- (UIView *)avatarSnapshotSourceView;

@end

@interface TGVoiceChatInviteCell : UITableViewCell

@end
