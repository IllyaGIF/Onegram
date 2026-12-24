#ifndef OG_TL_TLPAGE_DECLARED
#define OG_TL_TLPAGE_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"


@interface TLPage : NSObject <TLObject>

@property (retain, nonatomic) NSArray *blocks;
@property (retain, nonatomic) NSArray *photos;
@property (retain, nonatomic) NSArray *documents;

@end

@interface TLPage$pagePart : TLPage


@end

@interface TLPage$pageFull : TLPage


@end

#endif
