#ifndef OG_TL_TLMESSAGEENTITY_DECLARED
#define OG_TL_TLMESSAGEENTITY_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLInputUser;

@interface TLMessageEntity : NSObject <TLObject>

@property (assign, nonatomic) int32_t offset;
@property (assign, nonatomic) int32_t length;

@end

@interface TLMessageEntity$messageEntityUnknown : TLMessageEntity
@end

@interface TLMessageEntity$messageEntityMention : TLMessageEntity
@end

@interface TLMessageEntity$messageEntityHashtag : TLMessageEntity
@end

@interface TLMessageEntity$messageEntityBotCommand : TLMessageEntity
@end

@interface TLMessageEntity$messageEntityUrl : TLMessageEntity
@end

@interface TLMessageEntity$messageEntityEmail : TLMessageEntity
@end

@interface TLMessageEntity$messageEntityBold : TLMessageEntity
@end

@interface TLMessageEntity$messageEntityItalic : TLMessageEntity
@end

@interface TLMessageEntity$messageEntityCode : TLMessageEntity
@end

@interface TLMessageEntity$messageEntityPre : TLMessageEntity
@property (retain, nonatomic) NSString *language;
@end

@interface TLMessageEntity$messageEntityTextUrl : TLMessageEntity
@property (retain, nonatomic) NSString *url;
@end

@interface TLMessageEntity$messageEntityMentionName : TLMessageEntity

@property (assign, nonatomic) int64_t user_id;

@end

@interface TLMessageEntity$inputMessageEntityMentionName : TLMessageEntity
@property (retain, nonatomic) TLInputUser *user_id;
@end

@interface TLMessageEntity$messageEntityPhone : TLMessageEntity
@end

@interface TLMessageEntity$messageEntityCashtag : TLMessageEntity
@end

@interface TLMessageEntity$messageEntityUnderline : TLMessageEntity
@end

@interface TLMessageEntity$messageEntityStrike : TLMessageEntity
@end

@interface TLMessageEntity$messageEntitySpoiler : TLMessageEntity
@end

@interface TLMessageEntity$messageEntityBlockquote : TLMessageEntity

@property (nonatomic) int32_t flags;

@end

@interface TLMessageEntity$messageEntityFormattedDate : TLMessageEntity

@property (nonatomic) int32_t flags;
@property (nonatomic) int32_t date;

@end

@interface TLMessageEntity$messageEntityCustomEmoji : TLMessageEntity

@property (assign, nonatomic) int64_t document_id;

@end

#endif
