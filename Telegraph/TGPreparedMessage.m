/*
 * This is the source code of Telegram for iOS v. 1.1
 * It is licensed under GNU GPL v. 2 or later.
 * You should have received a copy of the license in this archive (see LICENSE).
 *
 * Copyright Peter Iakovlev, 2013.
 */

#import "TGPreparedMessage.h"
#import "TGSendAsSignals.h"
#import "TGMessageSendOptions.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGMessage.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGReplyMessageMediaAttachment.h"

@implementation TGPreparedMessage

- (int32_t)replyMessageId
{
    if (_replyMessage.mid != 0)
        return _replyMessage.mid;
    return _forumTopicId > 1 ? _forumTopicId : 0;
}

- (void)applyThreadToMessage:(TGMessage *)message
{
    if (_sendAs != nil)
    {
        NSMutableDictionary *properties = [message.contentProperties mutableCopy] ?: [[NSMutableDictionary alloc] init];
        properties[@"onegramSendAs"] = _sendAs;
        message.contentProperties = properties;
        message.fromUid = _sendAs.peerId;
    }

    if (_forumTopicId != 0)
    {
        NSMutableDictionary *properties = message.contentProperties != nil ? [message.contentProperties mutableCopy] : [[NSMutableDictionary alloc] init];
        properties[@"ios6ForumTopicId"] = [[TGMessageForumTopicContentProperty alloc] initWithTopicId:_forumTopicId];
        message.contentProperties = properties;
    }
    if (_monoforumPeerId != 0)
        message.savedPeerId = _monoforumPeerId;
    if (_effectId != 0)
    {
        NSMutableDictionary *properties = message.contentProperties != nil ? [message.contentProperties mutableCopy] : [[NSMutableDictionary alloc] init];
        properties[@"onegramEffect"] = [[TGMessageEffectContentProperty alloc] initWithEffectId:_effectId];
        message.contentProperties = properties;
    }
    if (_hasMediaSpoiler)
    {
        NSMutableDictionary *properties = message.contentProperties != nil ? [message.contentProperties mutableCopy] : [[NSMutableDictionary alloc] init];
        properties[TGMessageMediaSpoilerContentPropertyKey] = [[TGMessageMediaSpoilerContentProperty alloc] init];
        message.contentProperties = properties;
    }
    if (_sendOptions != nil)
    {
        NSMutableDictionary *properties = message.contentProperties != nil ? [message.contentProperties mutableCopy] : [[NSMutableDictionary alloc] init];
        properties[TGMessageSendOptionsContentPropertyKey] = _sendOptions;
        message.contentProperties = properties;
    }
}

- (void)applyReplyFragmentToMessage:(TGMessage *)message
{
    if (_replyQuoteText.length == 0 && _replyPollOption.length == 0 && _replyPeerId == 0)
        return;

    for (TGMediaAttachment *attachment in message.mediaAttachments)
    {
        if (attachment.type == TGReplyMessageMediaAttachmentType)
        {
            TGReplyMessageMediaAttachment *replyAttachment = (TGReplyMessageMediaAttachment *)attachment;
            replyAttachment.quoteText = _replyQuoteText;
            replyAttachment.quoteEntities = _replyQuoteText.length != 0 ? _replyQuoteEntities : nil;
            replyAttachment.pollOption = _replyQuoteText.length != 0 ? nil : _replyPollOption;
            replyAttachment.replyPeerId = _replyPeerId;
            break;
        }
    }
}

- (TGMessage *)message
{
    return nil;
}

@end
