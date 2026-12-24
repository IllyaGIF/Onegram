#ifndef OG_COMPAT_PHOTOS_H
#define OG_COMPAT_PHOTOS_H

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <CoreLocation/CoreLocation.h>
#import <AVFoundation/AVFoundation.h>

#if __IPHONE_OS_VERSION_MAX_ALLOWED < 80000

#if __IPHONE_OS_VERSION_MAX_ALLOWED < 40000
@class AVAudioMix, AVAssetExportSession, AVPlayerItem;
#endif

@class PHAssetCollection, PHLivePhoto;

@interface PHObject : NSObject
@property (nonatomic, readonly) NSString *localIdentifier;
@end

@interface PHFetchOptions : NSObject
@property (nonatomic, copy) NSArray *sortDescriptors;
@property (nonatomic, retain) NSPredicate *predicate;
@end

@interface PHFetchResult : NSObject <NSFastEnumeration>
@property (nonatomic, readonly) NSUInteger count;
@property (nonatomic, readonly) id firstObject;
- (id)objectAtIndex:(NSUInteger)index;
- (NSUInteger)indexOfObject:(id)object;
- (void)enumerateObjectsUsingBlock:(void (^)(id obj, NSUInteger idx, BOOL *stop))block;
@end

typedef NSInteger PHAssetMediaType;
enum
{
    PHAssetMediaTypeUnknown = 0,
    PHAssetMediaTypeImage = 1,
    PHAssetMediaTypeVideo = 2
};

typedef NSUInteger PHAssetMediaSubtype;
typedef NSUInteger PHAssetMediaSubtypes;
enum
{
    PHAssetMediaSubtypePhotoPanorama = 1 << 0,
    PHAssetMediaSubtypePhotoHDR = 1 << 1,
    PHAssetMediaSubtypePhotoScreenshot = 1 << 2,
    PHAssetMediaSubtypePhotoLive = 1 << 3,
    PHAssetMediaSubtypeVideoStreamed = 1 << 16,
    PHAssetMediaSubtypeVideoHighFrameRate = 1 << 17,
    PHAssetMediaSubtypeVideoTimelapse = 1 << 18
};

typedef NSInteger PHContentEditingInputRequestID;

@interface PHAsset : PHObject
@property (nonatomic, readonly) PHAssetMediaType mediaType;
@property (nonatomic, readonly) PHAssetMediaSubtypes mediaSubtypes;
@property (nonatomic, readonly) CGSize pixelSize;
@property (nonatomic, readonly) NSUInteger pixelWidth;
@property (nonatomic, readonly) NSUInteger pixelHeight;
@property (nonatomic, readonly) NSDate *creationDate;
@property (nonatomic, readonly) NSTimeInterval duration;
@property (nonatomic, readonly) BOOL representsBurst;
+ (PHFetchResult *)fetchAssetsWithOptions:(PHFetchOptions *)options;
+ (PHFetchResult *)fetchAssetsWithMediaType:(PHAssetMediaType)mediaType options:(PHFetchOptions *)options;
+ (PHFetchResult *)fetchAssetsWithLocalIdentifiers:(NSArray *)identifiers options:(PHFetchOptions *)options;
+ (PHFetchResult *)fetchAssetsInAssetCollection:(PHAssetCollection *)assetCollection options:(PHFetchOptions *)options;
- (void)requestContentEditingInputWithOptions:(id)options completionHandler:(void (^)(id contentEditingInput, NSDictionary *info))completionHandler;
- (void)cancelContentEditingInputRequest:(PHContentEditingInputRequestID)requestID;
@end

typedef NSInteger PHAssetCollectionType;
enum
{
    PHAssetCollectionTypeAlbum = 1,
    PHAssetCollectionTypeSmartAlbum = 2,
    PHAssetCollectionTypeMoment = 3
};

typedef NSInteger PHAssetCollectionSubtype;
enum
{
    PHAssetCollectionSubtypeAlbumRegular = 2,
    PHAssetCollectionSubtypeAlbumMyPhotoStream = 100,
    PHAssetCollectionSubtypeSmartAlbumPanoramas = 201,
    PHAssetCollectionSubtypeSmartAlbumVideos = 202,
    PHAssetCollectionSubtypeSmartAlbumFavorites = 203,
    PHAssetCollectionSubtypeSmartAlbumTimelapses = 204,
    PHAssetCollectionSubtypeSmartAlbumRecentlyAdded = 206,
    PHAssetCollectionSubtypeSmartAlbumBursts = 207,
    PHAssetCollectionSubtypeSmartAlbumSlomoVideos = 208,
    PHAssetCollectionSubtypeSmartAlbumUserLibrary = 209,
    PHAssetCollectionSubtypeSmartAlbumScreenshots = 211,
    PHAssetCollectionSubtypeSmartAlbumSelfPortraits = 212,
    PHAssetCollectionSubtypeAny = 0x7fffffff
};

@interface PHAssetCollection : PHObject
@property (nonatomic, readonly) PHAssetCollectionType assetCollectionType;
@property (nonatomic, readonly) PHAssetCollectionSubtype assetCollectionSubtype;
@property (nonatomic, readonly) NSUInteger estimatedAssetCount;
@property (nonatomic, readonly) NSString *localizedTitle;
@property (nonatomic, readonly) NSDate *startDate;
@property (nonatomic, readonly) NSDate *endDate;
@property (nonatomic, readonly) CLLocation *approximateLocation;
@property (nonatomic, readonly) NSArray *localizedLocationNames;
+ (PHFetchResult *)fetchAssetCollectionsWithType:(PHAssetCollectionType)type subtype:(PHAssetCollectionSubtype)subtype options:(PHFetchOptions *)options;
@end

@interface PHFetchResultChangeDetails : NSObject
@property (nonatomic, readonly) PHFetchResult *fetchResultBeforeChanges;
@property (nonatomic, readonly) PHFetchResult *fetchResultAfterChanges;
@property (nonatomic, readonly) BOOL hasIncrementalChanges;
@property (nonatomic, readonly) BOOL hasMoves;
@property (nonatomic, readonly) NSIndexSet *removedIndexes;
@property (nonatomic, readonly) NSIndexSet *insertedIndexes;
@property (nonatomic, readonly) NSIndexSet *changedIndexes;
- (void)enumerateMovesWithBlock:(void (^)(NSUInteger fromIndex, NSUInteger toIndex))handler;
@end

@interface PHChange : NSObject
- (PHFetchResultChangeDetails *)changeDetailsForFetchResult:(PHFetchResult *)object;
@end

@protocol PHPhotoLibraryChangeObserver <NSObject>
- (void)photoLibraryDidChange:(PHChange *)changeInstance;
@end

typedef NSInteger PHAuthorizationStatus;
enum
{
    PHAuthorizationStatusRestricted = 1,
    PHAuthorizationStatusDenied = 2,
    PHAuthorizationStatusAuthorized = 3
};

@interface PHPhotoLibrary : NSObject
+ (PHPhotoLibrary *)sharedPhotoLibrary;
+ (PHAuthorizationStatus)authorizationStatus;
+ (void)requestAuthorization:(void (^)(PHAuthorizationStatus status))handler;
- (void)registerChangeObserver:(id<PHPhotoLibraryChangeObserver>)observer;
- (void)unregisterChangeObserver:(id<PHPhotoLibraryChangeObserver>)observer;
- (void)performChanges:(void (^)(void))changeBlock completionHandler:(void (^)(BOOL success, NSError *error))completionHandler;
@end

@interface PHAssetChangeRequest : NSObject
+ (instancetype)creationRequestForAssetFromImage:(UIImage *)image;
+ (instancetype)creationRequestForAssetFromImageAtFileURL:(NSURL *)fileURL;
+ (instancetype)creationRequestForAssetFromVideoAtFileURL:(NSURL *)fileURL;
@end

typedef NSInteger PHImageRequestID;
enum
{
    PHInvalidImageRequestID = 0
};

typedef NSInteger PHImageContentMode;
enum
{
    PHImageContentModeAspectFit = 0,
    PHImageContentModeAspectFill = 1,
    PHImageContentModeDefault = PHImageContentModeAspectFit
};

typedef NSInteger PHImageRequestOptionsDeliveryMode;
enum
{
    PHImageRequestOptionsDeliveryModeOpportunistic = 0,
    PHImageRequestOptionsDeliveryModeHighQualityFormat = 1
};

typedef NSInteger PHImageRequestOptionsResizeMode;
enum
{
    PHImageRequestOptionsResizeModeNone = 0,
    PHImageRequestOptionsResizeModeFast = 1,
    PHImageRequestOptionsResizeModeExact = 2
};

typedef NSInteger PHVideoRequestOptionsDeliveryMode;
enum
{
    PHVideoRequestOptionsDeliveryModeHighQualityFormat = 1
};

@interface PHImageRequestOptions : NSObject <NSCopying>
@property (nonatomic) PHImageRequestOptionsDeliveryMode deliveryMode;
@property (nonatomic) PHImageRequestOptionsResizeMode resizeMode;
@property (nonatomic) BOOL networkAccessAllowed;
@property (nonatomic, copy) void (^progressHandler)(double progress, NSError *error, BOOL *stop, NSDictionary *info);
@end

@interface PHLivePhotoRequestOptions : NSObject
@property (nonatomic) PHImageRequestOptionsDeliveryMode deliveryMode;
@property (nonatomic) BOOL networkAccessAllowed;
@property (nonatomic, copy) void (^progressHandler)(double progress, NSError *error, BOOL *stop, NSDictionary *info);
@end

@interface PHVideoRequestOptions : NSObject
@property (nonatomic) PHVideoRequestOptionsDeliveryMode deliveryMode;
@property (nonatomic) BOOL networkAccessAllowed;
@property (nonatomic, copy) void (^progressHandler)(double progress, NSError *error, BOOL *stop, NSDictionary *info);
@end

static NSString *const PHImageResultIsInCloudKey = @"PHImageResultIsInCloudKey";
static NSString *const PHImageResultIsDegradedKey = @"PHImageResultIsDegradedKey";
static NSString *const PHImageCancelledKey = @"PHImageCancelledKey";
static NSString *const PHImageFileURLKey = @"PHImageFileURLKey";

#define PHImageManagerMaximumSize CGSizeMake(-1.0f, -1.0f)

@interface PHImageManager : NSObject
+ (PHImageManager *)defaultManager;
- (PHImageRequestID)requestImageForAsset:(PHAsset *)asset targetSize:(CGSize)targetSize contentMode:(PHImageContentMode)contentMode options:(PHImageRequestOptions *)options resultHandler:(void (^)(UIImage *result, NSDictionary *info))resultHandler;
- (PHImageRequestID)requestImageDataForAsset:(PHAsset *)asset options:(PHImageRequestOptions *)options resultHandler:(void (^)(NSData *imageData, NSString *dataUTI, UIImageOrientation orientation, NSDictionary *info))resultHandler;
- (PHImageRequestID)requestLivePhotoForAsset:(PHAsset *)asset targetSize:(CGSize)targetSize contentMode:(PHImageContentMode)contentMode options:(PHLivePhotoRequestOptions *)options resultHandler:(void (^)(PHLivePhoto *livePhoto, NSDictionary *info))resultHandler;
- (PHImageRequestID)requestPlayerItemForVideo:(PHAsset *)asset options:(PHVideoRequestOptions *)options resultHandler:(void (^)(AVPlayerItem *playerItem, NSDictionary *info))resultHandler;
- (PHImageRequestID)requestExportSessionForVideo:(PHAsset *)asset options:(PHVideoRequestOptions *)options exportPreset:(NSString *)exportPreset resultHandler:(void (^)(AVAssetExportSession *exportSession, NSDictionary *info))resultHandler;
- (PHImageRequestID)requestAVAssetForVideo:(PHAsset *)asset options:(PHVideoRequestOptions *)options resultHandler:(void (^)(AVAsset *asset, AVAudioMix *audioMix, NSDictionary *info))resultHandler;
- (void)cancelImageRequest:(PHImageRequestID)requestID;
@end

@interface PHCachingImageManager : PHImageManager
- (void)startCachingImagesForAssets:(NSArray *)assets targetSize:(CGSize)targetSize contentMode:(PHImageContentMode)contentMode options:(PHImageRequestOptions *)options;
- (void)stopCachingImagesForAssets:(NSArray *)assets targetSize:(CGSize)targetSize contentMode:(PHImageContentMode)contentMode options:(PHImageRequestOptions *)options;
- (void)stopCachingImagesForAllAssets;
@end

@interface PHLivePhoto : NSObject
@end

typedef NSInteger PHAssetResourceType;
enum
{
    PHAssetResourceTypePairedVideo = 9
};

@interface PHAssetResource : NSObject
@property (nonatomic, readonly) PHAssetResourceType type;
+ (NSArray *)assetResourcesForLivePhoto:(PHLivePhoto *)livePhoto;
@end

@interface PHAssetResourceManager : NSObject
+ (PHAssetResourceManager *)defaultManager;
- (void)writeDataForAssetResource:(PHAssetResource *)resource toFile:(NSURL *)fileURL options:(id)options completionHandler:(void (^)(NSError *error))completionHandler;
@end

#else

#import <Photos/PHFetchOptions.h>
#import <Photos/PHFetchResult.h>
#import <Photos/PHAsset.h>
#import <Photos/PHCollection.h>
#import <Photos/PHChange.h>
#import <Photos/PHPhotoLibrary.h>
#import <Photos/PHAssetChangeRequest.h>
#import <Photos/PHImageManager.h>
#import <Photos/PHAssetResource.h>
#import <Photos/PHAssetResourceManager.h>

#endif

#endif
