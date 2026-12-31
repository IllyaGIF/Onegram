#import "TGStickerMessageViewModel.h"

@class TGDiceMediaAttachment;

@interface TGDiceMessageViewModel : TGStickerMessageViewModel

- (instancetype)initWithMessage:(TGMessage *)message dice:(TGDiceMediaAttachment *)dice authorPeer:(id)authorPeer context:(TGModernViewContext *)context replyHeader:(TGMessage *)replyHeader replyPeer:(id)replyPeer viaUser:(TGUser *)viaUser;

@end
