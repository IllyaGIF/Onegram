/*
 * This is the source code of Telegram for iOS v. 1.1
 * It is licensed under GNU GPL v. 2 or later.
 * You should have received a copy of the license in this archive (see LICENSE).
 *
 * Copyright Peter Iakovlev, 2013.
 */

#import <Foundation/Foundation.h>
#import "TGMediaPostingContext.h"

@class TGMessage;
@class TGSendAsPeer;
@class TGMessageSendOptions;
@class TGBotContextResultAttachment;
@class TGReplyMarkupAttachment;

@interface TGPreparedMessage : NSObject

@property (nonatomic) int64_t randomId;
@property (nonatomic) int32_t mid;
@property (nonatomic) int32_t date;
@property (nonatomic) bool isBroadcast;
@property (nonatomic) int64_t groupedId;
@property (nonatomic, strong) NSString *text;
@property (nonatomic, strong) NSArray *entities;

@property (nonatomic) int32_t replacingMid;

@property (nonatomic) int64_t targetPeerId;
@property (nonatomic) int32_t targetMessageId;

@property (nonatomic) int32_t messageLifetime;
@property (nonatomic) bool hasMediaSpoiler;

@property (nonatomic, strong) TGMessage *replyMessage;
@property (nonatomic, strong) NSString *replyQuoteText;
@property (nonatomic) int32_t replyQuoteOffset;
@property (nonatomic, strong) NSArray *replyQuoteEntities;
@property (nonatomic, strong) NSData *replyPollOption;
@property (nonatomic) int64_t replyPeerId;
@property (nonatomic) int32_t forumTopicId;
@property (nonatomic, strong) TGSendAsPeer *sendAs;
@property (nonatomic) int64_t monoforumPeerId;
@property (nonatomic) int64_t allowPaidStars;
@property (nonatomic) int64_t effectId;
@property (nonatomic, strong) TGMessageSendOptions *sendOptions;
@property (nonatomic, readonly) int32_t replyMessageId;
@property (nonatomic, strong) TGBotContextResultAttachment *botContextResult;
@property (nonatomic, strong) TGReplyMarkupAttachment *replyMarkup;

@property (nonatomic, strong) TGMediaPostingContext *postingContext;

@property (nonatomic, copy) void (^executeOnAdd)();

- (void)applyThreadToMessage:(TGMessage *)message;
- (void)applyReplyFragmentToMessage:(TGMessage *)message;
- (TGMessage *)message;

@end
