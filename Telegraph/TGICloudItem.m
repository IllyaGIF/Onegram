#import "TGICloudItem.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

@implementation TGICloudItem

+ (instancetype)iCloudItemWithUrl:(NSURL *)url
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 80000
    bool succeed = [url startAccessingSecurityScopedResource];
    if (!succeed)
        return nil;
#endif
    
    NSError *error = nil;
    NSDictionary *attributes = [[NSFileManager defaultManager] attributesOfItemAtPath:url.path error:&error];
    NSNumber *fileSizeValue = [attributes objectForKey:NSFileSize];
    if (error != nil || fileSizeValue == nil)
        return nil;
    
    TGICloudItem *item = [self iCloudItemWithUrl:url fileSize:[fileSizeValue unsignedIntegerValue]];
    
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 80000
    [url stopAccessingSecurityScopedResource];
#endif
    
    return item;
}

+ (instancetype)iCloudItemWithUrl:(NSURL *)url fileSize:(NSUInteger)fileSize
{
    TGICloudItem *item = [[TGICloudItem alloc] init];
    item->_fileId = TGStringMD5(url.absoluteString);
    item->_fileUrl = url;
    item->_fileName = [url.absoluteString.lastPathComponent stringByReplacingPercentEscapesUsingEncoding:NSUTF8StringEncoding];
    item->_fileSize = fileSize;
    
    return item;
}

@end

@interface TGICloudItemRequest ()
{
    NSURL *_url;
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 50000
    NSMetadataQuery *_query;
#endif
}

@property (nonatomic, copy) void (^completionBlock)(TGICloudItem *);

@end

@implementation TGICloudItemRequest

+ (bool)fileNeedsDownloadAtUrl:(NSURL *)url
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 70000
    id status = nil;
    [url getResourceValue:&status forKey:NSURLUbiquitousItemDownloadingStatusKey error:NULL];
    return status != nil && ![status isEqual:NSURLUbiquitousItemDownloadingStatusCurrent];
#elif __IPHONE_OS_VERSION_MAX_ALLOWED >= 50000
    NSNumber *isDownloading = nil;
    [url getResourceValue:&isDownloading forKey:NSURLUbiquitousItemIsDownloadingKey error:NULL];
    return [isDownloading boolValue];
#else
    return false;
#endif
}

+ (instancetype)requestICloudItemWithUrl:(NSURL *)url completion:(void (^)(TGICloudItem *))completion
{
    TGICloudItemRequest *request = [[TGICloudItemRequest alloc] init];
#if __IPHONE_OS_VERSION_MAX_ALLOWED < 50000
    request->_completed = true;
    TGICloudItem *item = [TGICloudItem iCloudItemWithUrl:url];
    if (completion != nil)
        completion(item);
    return request;
#else
    
    bool needsDownload = false;
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 80000
    needsDownload = [self fileNeedsDownloadAtUrl:url];
#endif
    if (!needsDownload)
    {
        request->_completed = true;
        
        TGICloudItem *item = [TGICloudItem iCloudItemWithUrl:url];
        if (completion != nil)
            completion(item);
        
        return request;
    }
    
    request->_url = url;
    request->_completionBlock = completion;

    
    request->_query = [[NSMetadataQuery alloc] init];
    #if __IPHONE_OS_VERSION_MAX_ALLOWED >= 80000
    [request->_query setSearchScopes:@[ NSMetadataQueryUbiquitousDocumentsScope, NSMetadataQueryAccessibleUbiquitousExternalDocumentsScope ]];
#else
    [request->_query setSearchScopes:@[ NSMetadataQueryUbiquitousDocumentsScope ]];
#endif
    [request->_query setPredicate:[NSPredicate predicateWithFormat:@"%K.lastPathComponent = %@", NSMetadataItemURLKey, url.lastPathComponent]];
    [request->_query setValueListAttributes:@[ NSMetadataItemFSSizeKey ]];
    
    [[NSNotificationCenter defaultCenter] addObserver:request selector:@selector(metadataQueryDidFinishGathering:) name:NSMetadataQueryDidFinishGatheringNotification object:request->_query];
    
    [[NSNotificationCenter defaultCenter] addObserver:request selector:@selector(metadataQueryDidUpdate:) name:NSMetadataQueryDidUpdateNotification object:request->_query];
    
    [request->_query startQuery];
    
    return request;
#endif
}

- (void)metadataQueryDidUpdate:(NSNotification *)__unused notification
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 50000
    NSLog(@"a");
#endif
}

- (void)metadataQueryDidFinishGathering:(NSNotification *)__unused notification
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 50000
    [_query disableUpdates];
    
    NSMetadataItem *metadataItem = _query.results.firstObject;
    if (metadataItem == nil)
    {
        [_query enableUpdates];
        return;
    }
    
    [_query stopQuery];
    
    [[NSNotificationCenter defaultCenter] removeObserver:self name:NSMetadataQueryDidFinishGatheringNotification object:_query];
    [[NSNotificationCenter defaultCenter] removeObserver:self name:NSMetadataQueryDidUpdateNotification object:_query];
    _query = nil;

    if (self.completionBlock == nil)
        return;
    
    if (metadataItem == nil)
    {
        self.completionBlock(nil);
        return;
    }
    
    NSUInteger fileSize = [[metadataItem valueForAttribute:NSMetadataItemFSSizeKey] unsignedIntegerValue];
    if (fileSize == 0)
    {
        self.completionBlock(nil);
        return;
    }
    
    TGICloudItem *item = [TGICloudItem iCloudItemWithUrl:_url fileSize:fileSize];
    
    if (self.completionBlock != nil)
        self.completionBlock(item);
#endif
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

@end
