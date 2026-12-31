#import <UIKit/UIKit.h>

#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

@class TGMediaAttachment;
@class TGDocumentMediaAttachment;
@class TGRichMessageBlock;

typedef enum {
    TGArticleMediaKindPhoto = 0,
    TGArticleMediaKindVideo = 1,
    TGArticleMediaKindFile = 2,
    TGArticleMediaKindAudio = 3,
    TGArticleMediaKindLocation = 4
} TGArticleMediaKind;

@interface TGArticleMedia : NSObject <NSCoding>

@property (nonatomic, readonly) TGArticleMediaKind kind;
@property (nonatomic, readonly) CGSize size;
@property (nonatomic, strong, readonly) NSString *title;
@property (nonatomic, strong, readonly) NSString *subtitle;
@property (nonatomic, strong, readonly) UIImage *previewImage;
@property (nonatomic, strong, readonly) TGMediaAttachment *attachment;
@property (nonatomic, readonly) double latitude;
@property (nonatomic, readonly) double longitude;
@property (nonatomic) CGFloat progress;
@property (nonatomic) bool failed;

+ (instancetype)mediaWithImage:(UIImage *)image;
+ (instancetype)mediaWithVideoPath:(NSString *)path;
+ (instancetype)mediaWithFilePath:(NSString *)path fileName:(NSString *)fileName;
+ (instancetype)mediaWithDocument:(TGDocumentMediaAttachment *)document;
+ (instancetype)mediaWithLatitude:(double)latitude longitude:(double)longitude title:(NSString *)title;

- (bool)isVisual;
- (bool)isReady;
- (bool)needsUpload;
- (SSignal *)upload;
- (void)removeLocalFile;
- (TGRichMessageBlock *)richBlockWithSpoiler:(bool)spoiler;

@end
