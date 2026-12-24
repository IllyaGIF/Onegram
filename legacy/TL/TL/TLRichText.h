#ifndef OG_TL_TLRICHTEXT_DECLARED
#define OG_TL_TLRICHTEXT_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@class TLRichText;

@interface TLRichText : NSObject <TLObject>


@end

@interface TLRichText$textEmpty : TLRichText
@end

@interface TLRichText$textPlain : TLRichText
@property (retain, nonatomic) NSString *text;
@end

@interface TLRichText$textBold : TLRichText
@property (retain, nonatomic) TLRichText *text;
@end

@interface TLRichText$textItalic : TLRichText
@property (retain, nonatomic) TLRichText *text;
@end

@interface TLRichText$textUnderline : TLRichText
@property (retain, nonatomic) TLRichText *text;
@end

@interface TLRichText$textStrike : TLRichText
@property (retain, nonatomic) TLRichText *text;
@end

@interface TLRichText$textFixed : TLRichText
@property (retain, nonatomic) TLRichText *text;
@end

@interface TLRichText$textUrl : TLRichText
@property (retain, nonatomic) TLRichText *text;
@property (retain, nonatomic) NSString *url;
@property (assign, nonatomic) int64_t webpage_id;
@end

@interface TLRichText$textEmail : TLRichText
@property (retain, nonatomic) TLRichText *text;
@property (retain, nonatomic) NSString *email;
@end

@interface TLRichText$textConcat : TLRichText
@property (retain, nonatomic) NSArray *texts;
@end

#endif
