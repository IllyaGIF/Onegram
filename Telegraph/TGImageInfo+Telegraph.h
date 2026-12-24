/*
 * This is the source code of Telegram for iOS v. 1.1
 * It is licensed under GNU GPL v. 2 or later.
 * You should have received a copy of the license in this archive (see LICENSE).
 *
 * Copyright Peter Iakovlev, 2013.
 */

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TL/TLMetaScheme.h"

#import "SecretLayer23.h"
#import "SecretLayer46.h"
#import "SecretLayer66.h"
#import "SecretLayer73.h"

#ifdef __cplusplus
extern "C" {
#endif

NSString *extractFileUrl(id fileLocation);
NSString *TGFileReferenceUri(NSString *kind, int32_t datacenterId, int64_t fileId, int64_t accessHash, int32_t size, NSString *sizeType, NSData *fileReference);
NSString *TGPeerPhotoUri(int32_t datacenterId, int32_t peerType, int64_t peerId, int64_t accessHash, int64_t photoId, bool big);
TLInputFileLocation *TGFileLocationFromReferenceUri(NSString *uri, NSData *knownReference, NSInteger *datacenterId, int64_t *fileId);
TLInputFileLocation *TGPeerPhotoLocationFromUri(NSString *uri, NSInteger *datacenterId, int64_t *photoId);
    
#ifdef __cplusplus
}
#endif

@interface TGImageInfo (Telegraph)

- (NSString *)imageUrlForPreviewWithSize:(CGSize *)size;
- (NSString *)imageUrlForStrippedPreview;

- (id)initWithTelegraphSizesDescription:(NSArray *)sizesDesc;
- (id)initWithTelegraphSizesDescription:(NSArray *)sizesDesc cachedData:(__autoreleasing NSData **)cachedData;
- (id)initWithTelegraphPhotoDesc:(TLPhoto$photo *)photo cachedData:(__autoreleasing NSData **)cachedData;
- (id)initWithSecret23SizesDescription:(NSArray *)sizesDesc cachedData:(__autoreleasing NSData **)cachedData;
- (id)initWithSecret46SizesDescription:(NSArray *)sizesDesc cachedData:(__autoreleasing NSData **)cachedData;
- (id)initWithSecret66SizesDescription:(NSArray *)sizesDesc cachedData:(__autoreleasing NSData **)cachedData;
- (id)initWithSecret73SizesDescription:(NSArray *)sizesDesc cachedData:(__autoreleasing NSData **)cachedData;

@end
