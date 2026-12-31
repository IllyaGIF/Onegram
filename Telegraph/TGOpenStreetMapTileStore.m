#import "TGOpenStreetMapTileStore.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGOpenStreetMapGeometry.h"
#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"
#import "../OnegramCore/OGCoreHTTPSFetch.h"
#import "../OnegramCore/OGOnegramCore.h"

#import "TGOnegramUpdater.h"

static const char *const TGOpenStreetMapHost = "tile.openstreetmap.org";
static NSString *const TGOpenStreetMapContactURL = @"https://github.com/IllyaGIF/Onegram";
static const NSUInteger TGOpenStreetMapWorkerCount = 2;
static const NSUInteger TGOpenStreetMapMemoryTileLimit = 48;
static const NSUInteger TGOpenStreetMapDiskTileLimit = 1500;
static const uint64_t TGOpenStreetMapTileLengthLimit = 1024 * 1024;
static const int TGOpenStreetMapIdleTimeoutSeconds = 15;
static const NSTimeInterval TGOpenStreetMapDefaultLifetime = 7.0 * 24.0 * 60.0 * 60.0;

static NSString *const TGOpenStreetMapStoredData = @"data";
static NSString *const TGOpenStreetMapStoredExpiration = @"expires";
static NSString *const TGOpenStreetMapStoredEntityTag = @"etag";

@interface TGOpenStreetMapTileRequest : NSObject

@property (nonatomic, strong) TGOpenStreetMapTile *tile;
@property (nonatomic, strong) NSMutableArray *subscribers;

@end

@implementation TGOpenStreetMapTileRequest

@end

@interface TGOpenStreetMapResponse : NSObject

@property (nonatomic, strong) NSMutableData *body;
@property (nonatomic, strong) NSString *entityTag;
@property (nonatomic) NSTimeInterval lifetime;
@property (nonatomic) bool blocked;
@property (nonatomic) int statusCode;

@end

@implementation TGOpenStreetMapResponse

@end

static int TGOpenStreetMapReceiveBody(void *context, const uint8_t *bytes, size_t length, __unused int64_t expectedLength)
{
    [((__bridge TGOpenStreetMapResponse *)context).body appendBytes:bytes length:length];
    return 0;
}

static void TGOpenStreetMapReceiveHeader(void *context, const char *name, const char *value)
{
    TGOpenStreetMapResponse *response = (__bridge TGOpenStreetMapResponse *)context;
    if (strcasecmp(name, "ETag") == 0)
        response.entityTag = [[NSString alloc] initWithUTF8String:value];
    else if (strcasecmp(name, "X-Blocked") == 0)
        response.blocked = true;
    else if (strcasecmp(name, "Cache-Control") == 0)
    {
        const char *maximumAge = strcasestr(value, "max-age=");
        if (maximumAge != NULL)
            response.lifetime = MAX(0.0, strtod(maximumAge + strlen("max-age="), NULL));
    }
}

@interface TGOpenStreetMapTileStore ()
{
    NSCondition *_condition;
    NSMutableDictionary *_memoryTiles;
    NSMutableDictionary *_requests;
    NSMutableArray *_waitingRequests;
    NSString *_directory;
    bool _workersStarted;
}

@end

@implementation TGOpenStreetMapTileStore

+ (instancetype)instance
{
    static TGOpenStreetMapTileStore *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        instance = [[TGOpenStreetMapTileStore alloc] init];
    });
    return instance;
}

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        _condition = [[NSCondition alloc] init];
        _memoryTiles = [[NSMutableDictionary alloc] init];
        _requests = [[NSMutableDictionary alloc] init];
        _waitingRequests = [[NSMutableArray alloc] init];
        NSArray *cacheDirectories = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, true);
        _directory = [cacheDirectories[0] stringByAppendingPathComponent:@"openstreetmap-tiles"];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(removeMemoryTiles) name:UIApplicationDidReceiveMemoryWarningNotification object:nil];
    }
    return self;
}

- (void)removeMemoryTiles
{
    [_condition lock];
    [_memoryTiles removeAllObjects];
    [_condition unlock];
}

- (UIImage *)cachedTileWithX:(NSInteger)x y:(NSInteger)y zoom:(NSInteger)zoom
{
    NSString *key = [[TGOpenStreetMapTile alloc] initWithX:x y:y zoom:zoom].key;
    [_condition lock];
    UIImage *image = _memoryTiles[key];
    [_condition unlock];
    return image;
}

- (SSignal *)tileWithX:(NSInteger)x y:(NSInteger)y zoom:(NSInteger)zoom
{
    TGOpenStreetMapTile *tile = [[TGOpenStreetMapTile alloc] initWithX:x y:y zoom:zoom];
    return [[SSignal alloc] initWithGenerator:^id<SDisposable>(SSubscriber *subscriber)
    {
        [_condition lock];
        UIImage *image = _memoryTiles[tile.key];
        if (image != nil)
        {
            [_condition unlock];
            [subscriber putNext:image];
            [subscriber putCompletion];
            return nil;
        }
        
        TGOpenStreetMapTileRequest *request = _requests[tile.key];
        if (request == nil)
        {
            request = [[TGOpenStreetMapTileRequest alloc] init];
            request.tile = tile;
            request.subscribers = [[NSMutableArray alloc] init];
            _requests[tile.key] = request;
            [_waitingRequests addObject:request];
        }
        [request.subscribers addObject:subscriber];
        [self startWorkersIfNeeded];
        [_condition signal];
        [_condition unlock];
        
        __weak SSubscriber *weakSubscriber = subscriber;
        return [[SBlockDisposable alloc] initWithBlock:^
        {
            [self removeSubscriber:weakSubscriber fromRequest:request];
        }];
    }];
}

- (void)removeSubscriber:(SSubscriber *)subscriber fromRequest:(TGOpenStreetMapTileRequest *)request
{
    [_condition lock];
    if (subscriber != nil)
        [request.subscribers removeObjectIdenticalTo:subscriber];
    NSUInteger waitingIndex = [_waitingRequests indexOfObjectIdenticalTo:request];
    if (request.subscribers.count == 0 && waitingIndex != NSNotFound)
    {
        [_waitingRequests removeObjectAtIndex:waitingIndex];
        [_requests removeObjectForKey:request.tile.key];
    }
    [_condition unlock];
}

#pragma mark -

- (void)startWorkersIfNeeded
{
    if (_workersStarted)
        return;
    _workersStarted = true;
    for (NSUInteger index = 0; index < TGOpenStreetMapWorkerCount; index++)
        [NSThread detachNewThreadSelector:@selector(runWorker:) toTarget:self withObject:@(index)];
}

- (void)runWorker:(NSNumber *)index
{
    @autoreleasepool
    {
        if ([index unsignedIntegerValue] == 0)
            [self prepareDirectory];
    }
    while (true)
    {
        @autoreleasepool
        {
            [_condition lock];
            while (_waitingRequests.count == 0)
                [_condition wait];
            TGOpenStreetMapTileRequest *request = [_waitingRequests lastObject];
            [_waitingRequests removeLastObject];
            [_condition unlock];
            [self finishRequest:request withImage:[self loadTile:request.tile]];
        }
    }
}

- (void)finishRequest:(TGOpenStreetMapTileRequest *)request withImage:(UIImage *)image
{
    [_condition lock];
    if (image != nil)
    {
        if (_memoryTiles.count >= TGOpenStreetMapMemoryTileLimit)
            [_memoryTiles removeAllObjects];
        _memoryTiles[request.tile.key] = image;
    }
    [_requests removeObjectForKey:request.tile.key];
    NSArray *subscribers = [request.subscribers copy];
    [_condition unlock];
    
    for (SSubscriber *subscriber in subscribers)
    {
        if (image != nil)
        {
            [subscriber putNext:image];
            [subscriber putCompletion];
        }
        else
            [subscriber putError:nil];
    }
}

- (void)prepareDirectory
{
    NSFileManager *fileManager = [NSFileManager defaultManager];
    [fileManager createDirectoryAtPath:_directory withIntermediateDirectories:true attributes:nil error:nil];
    NSArray *fileNames = [fileManager contentsOfDirectoryAtPath:_directory error:nil];
    if (fileNames.count <= TGOpenStreetMapDiskTileLimit)
        return;
    
    NSMutableDictionary *modificationDates = [[NSMutableDictionary alloc] init];
    for (NSString *fileName in fileNames)
    {
        NSDictionary *attributes = [fileManager attributesOfItemAtPath:[_directory stringByAppendingPathComponent:fileName] error:nil];
        modificationDates[fileName] = [attributes fileModificationDate] ?: [NSDate distantPast];
    }
    NSArray *oldestFirst = [modificationDates keysSortedByValueUsingSelector:@selector(compare:)];
    for (NSString *fileName in [oldestFirst subarrayWithRange:NSMakeRange(0, oldestFirst.count - TGOpenStreetMapDiskTileLimit / 2)])
        [fileManager removeItemAtPath:[_directory stringByAppendingPathComponent:fileName] error:nil];
}

- (UIImage *)loadTile:(TGOpenStreetMapTile *)tile
{
    NSString *path = [_directory stringByAppendingPathComponent:[tile.key stringByAppendingString:@".plist"]];
    NSDictionary *storedTile = [[NSDictionary alloc] initWithContentsOfFile:path];
    NSData *storedData = storedTile[TGOpenStreetMapStoredData];
    UIImage *storedImage = storedData == nil ? nil : [[UIImage alloc] initWithData:storedData];
    if (storedImage != nil && [storedTile[TGOpenStreetMapStoredExpiration] timeIntervalSinceNow] > 0.0)
        return storedImage;
    
    TGOpenStreetMapResponse *response = [self fetchTile:tile entityTag:storedImage != nil ? storedTile[TGOpenStreetMapStoredEntityTag] : nil];
    if (response == nil || response.blocked)
        return storedImage;
    
    NSData *data = response.statusCode == 200 ? response.body : (response.statusCode == 304 ? storedData : nil);
    UIImage *image = response.statusCode == 200 ? [[UIImage alloc] initWithData:data] : storedImage;
    if (data == nil || image == nil)
        return storedImage;
    
    NSMutableDictionary *updatedTile = [[NSMutableDictionary alloc] init];
    updatedTile[TGOpenStreetMapStoredData] = data;
    updatedTile[TGOpenStreetMapStoredExpiration] = [NSDate dateWithTimeIntervalSinceNow:response.lifetime];
    NSString *entityTag = response.entityTag ?: (response.statusCode == 304 ? storedTile[TGOpenStreetMapStoredEntityTag] : nil);
    if (entityTag != nil)
        updatedTile[TGOpenStreetMapStoredEntityTag] = entityTag;
    NSData *serializedTile = [NSPropertyListSerialization dataFromPropertyList:updatedTile format:NSPropertyListBinaryFormat_v1_0 errorDescription:nil];
    [serializedTile writeToFile:path atomically:true];
    return image;
}

- (TGOpenStreetMapResponse *)fetchTile:(TGOpenStreetMapTile *)tile entityTag:(NSString *)entityTag
{
    OGOnegramCore *core = [OGOnegramCore sharedCore];
    uint16_t proxyPort = 0;
    if (OGCoreUsesSOCKS(core.mode))
    {
        proxyPort = core.streamProxyPort;
        if (proxyPort == 0)
            return nil;
    }
    
    NSString *path = [[NSString alloc] initWithFormat:@"/%d/%d/%d.png", (int)tile.zoom, (int)tile.x, (int)tile.y];
    NSString *userAgent = [[NSString alloc] initWithFormat:@"User-Agent: Onegram/%@ (+%@)", [TGOnegramUpdater currentVersion], TGOpenStreetMapContactURL];
    NSString *condition = entityTag.length == 0 ? nil : [@"If-None-Match: " stringByAppendingString:entityTag];
    const char *headers[] = {[userAgent UTF8String], "Accept: image/png", condition == nil ? NULL : [condition UTF8String], NULL};
    
    TGOpenStreetMapResponse *response = [[TGOpenStreetMapResponse alloc] init];
    response.body = [[NSMutableData alloc] init];
    response.lifetime = TGOpenStreetMapDefaultLifetime;
    
    OGCoreFetchRequest request;
    memset(&request, 0, sizeof(request));
    request.host = TGOpenStreetMapHost;
    request.port = 443;
    request.path = [path UTF8String];
    request.headers = headers;
    request.idleTimeoutSeconds = TGOpenStreetMapIdleTimeoutSeconds;
    request.maximumBodyLength = TGOpenStreetMapTileLengthLimit;
    request.receiveBody = TGOpenStreetMapReceiveBody;
    request.receiveHeader = TGOpenStreetMapReceiveHeader;
    request.context = (__bridge void *)response;
    request.socksPort = proxyPort;
    
    OGCoreFetchHead head;
    memset(&head, 0, sizeof(head));
    if (OGCoreHTTPSFetch(&request, &head) != OGCoreFetchStatusOK)
        return nil;
    response.statusCode = head.statusCode;
    return response;
}

#pragma mark -

- (SSignal *)mapImageWithCenter:(CLLocationCoordinate2D)center zoom:(NSInteger)zoom size:(CGSize)size
{
    double mapPointsPerPoint = MKMapRectWorld.size.width / (TGOpenStreetMapTileSide * pow(2.0, zoom));
    MKMapPoint centerPoint = MKMapPointForCoordinate(center);
    MKMapRect mapRect = MKMapRectMake(centerPoint.x - size.width * mapPointsPerPoint / 2.0, centerPoint.y - size.height * mapPointsPerPoint / 2.0, size.width * mapPointsPerPoint, size.height * mapPointsPerPoint);
    NSArray *tiles = [TGOpenStreetMapTile tilesInMapRect:mapRect zoom:zoom];
    if (tiles.count == 0)
        return [SSignal fail:nil];
    
    NSMutableArray *signals = [[NSMutableArray alloc] init];
    for (TGOpenStreetMapTile *tile in tiles)
        [signals addObject:[self tileWithX:tile.x y:tile.y zoom:tile.zoom]];
    return [[[SSignal combineSignals:signals] take:1] map:^UIImage *(NSArray *images)
    {
        UIGraphicsBeginImageContextWithOptions(size, true, 1.0f);
        for (NSUInteger index = 0; index < tiles.count; index++)
        {
            MKMapRect tileRect = ((TGOpenStreetMapTile *)tiles[index]).mapRect;
            CGPoint origin = CGPointMake((CGFloat)((tileRect.origin.x - mapRect.origin.x) / mapPointsPerPoint), (CGFloat)((tileRect.origin.y - mapRect.origin.y) / mapPointsPerPoint));
            [(UIImage *)images[index] drawInRect:CGRectMake(CGFloor(origin.x), CGFloor(origin.y), TGOpenStreetMapTileSide, TGOpenStreetMapTileSide)];
        }
        UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
        return image;
    }];
}

@end
