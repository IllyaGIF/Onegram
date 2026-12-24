#import <Foundation/Foundation.h>

@interface OGSharePreparedMedia : NSObject

@property (nonatomic, strong) NSString *path;
@property (nonatomic, strong) NSString *fileName;
@property (nonatomic, strong) NSString *mimeType;
@property (nonatomic, strong) NSArray *attributes;
@property (nonatomic, strong) NSString *thumbnailPath;
@property (nonatomic) bool isPhoto;

@end

@interface OGShareItem : NSObject

@property (nonatomic, strong, readonly) NSString *text;

+ (void)loadItemsFromExtensionItems:(NSArray *)extensionItems completion:(void (^)(NSArray *items))completion;
+ (void)removeTemporaryFiles;

- (void)prepareMediaWithCompletion:(void (^)(OGSharePreparedMedia *media))completion;

@end
