#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>

extern NSData *OGExtensionFilenameAttribute(NSString *fileName);
extern NSData *OGExtensionVideoAttribute(CGSize size, int32_t duration);
extern NSData *OGExtensionAudioAttribute(int32_t duration, NSString *title, NSString *performer);
extern NSData *OGExtensionPhotoMedia(NSData *inputFile);
extern NSData *OGExtensionDocumentMedia(NSData *inputFile, NSData *inputThumbnail, NSString *mimeType, NSArray *attributes);
