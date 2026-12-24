#ifndef OG_TL_TLPASSWORDKDFALGO_DECLARED
#define OG_TL_TLPASSWORDKDFALGO_DECLARED

#import <Foundation/Foundation.h>

#import "TLObject.h"
#import "TLMetaRpc.h"

@interface TLPasswordKdfAlgo : NSObject <TLObject>

@end


@interface TLPasswordKdfAlgo$passwordKdfAlgoUnknown : TLPasswordKdfAlgo

@end

@interface TLPasswordKdfAlgo$passwordKdfAlgoSHA256SHA256PBKDF2HMACSHA512iter100000SHA256ModPow : TLPasswordKdfAlgo

@property (retain, nonatomic) NSData *salt1;
@property (retain, nonatomic) NSData *salt2;
@property (assign, nonatomic) int32_t g;
@property (retain, nonatomic) NSData *p;

@end

#endif
