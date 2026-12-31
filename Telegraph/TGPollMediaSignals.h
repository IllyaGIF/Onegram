#import <UIKit/UIKit.h>

#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

@class TGMediaAttachment;
@class TGDocumentMediaAttachment;
@class TLInputMedia;
@class TLMessageMedia;

@interface TGPollAttachedMedia : NSObject

@property (nonatomic, strong, readonly) TGMediaAttachment *attachment;
@property (nonatomic, strong, readonly) TLInputMedia *inputMedia;
@property (nonatomic, strong, readonly) UIImage *previewImage;
@property (nonatomic, strong) TLMessageMedia *telegraphMedia;

- (instancetype)initWithAttachment:(TGMediaAttachment *)attachment inputMedia:(TLInputMedia *)inputMedia previewImage:(UIImage *)previewImage;

@end

@interface TGPollMediaSignals : NSObject

+ (SSignal *)uploadedPhotoWithImage:(UIImage *)image peerId:(int64_t)peerId accessHash:(int64_t)accessHash;
+ (SSignal *)uploadedVideoWithPath:(NSString *)path peerId:(int64_t)peerId accessHash:(int64_t)accessHash;
+ (SSignal *)uploadedDocumentWithPath:(NSString *)path fileName:(NSString *)fileName mimeType:(NSString *)mimeType peerId:(int64_t)peerId accessHash:(int64_t)accessHash;
+ (TGPollAttachedMedia *)attachedMediaWithDocument:(TGDocumentMediaAttachment *)document;
+ (TGPollAttachedMedia *)attachedMediaWithAttachment:(TGMediaAttachment *)attachment;

@end
