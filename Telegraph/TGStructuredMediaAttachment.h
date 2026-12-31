#import "../submodules/LegacyComponents/LegacyComponents/TGMediaAttachment.h"

@class TGMessage;
@class TGTLDynamicObject;

@interface TGStructuredMediaAttachment : TGMediaAttachment <TGMediaAttachmentParser, NSCoding>

- (NSString *)previewText;
- (TGStructuredMediaAttachment *)attachmentForSending;
- (TGTLDynamicObject *)telegraphInputMedia;
- (NSString *)chatListTextWithAttachments:(NSArray *)attachments isChannelGroup:(bool)isChannelGroup;

+ (instancetype)attachmentInMediaAttachments:(NSArray *)mediaAttachments;
+ (instancetype)attachmentInMessage:(TGMessage *)message;

@end
