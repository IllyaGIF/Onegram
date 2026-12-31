#import "MHFilePicker.h"

#include "page/file_choice.h"

static NSString* const kImageMedia = @"public.image";
static NSString* const kMovieMedia = @"public.movie";
static const CGFloat kPhotoQuality = 0.9f;

enum { kSourceLibrary, kSourceCamera, kSourceFiles };

static NSString* typeForName(NSString* name)
{
    static NSDictionary* types = [[NSDictionary alloc] initWithObjectsAndKeys:
        @"image/jpeg", @"jpg", @"image/jpeg", @"jpeg", @"image/png", @"png", @"image/gif", @"gif", @"image/webp", @"webp", @"image/svg+xml", @"svg",
        @"image/bmp", @"bmp", @"image/heic", @"heic", @"video/mp4", @"mp4", @"video/mp4", @"m4v", @"video/quicktime", @"mov", @"video/webm", @"webm",
        @"audio/mpeg", @"mp3", @"audio/mp4", @"m4a", @"audio/wav", @"wav", @"audio/ogg", @"ogg", @"application/pdf", @"pdf", @"application/zip", @"zip",
        @"text/plain", @"txt", @"text/csv", @"csv", @"text/html", @"html", @"text/html", @"htm", @"application/json", @"json", @"application/rtf", @"rtf",
        @"application/msword", @"doc", @"application/vnd.openxmlformats-officedocument.wordprocessingml.document", @"docx",
        @"application/vnd.ms-excel", @"xls", @"application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", @"xlsx",
        @"application/vnd.ms-powerpoint", @"ppt", @"application/vnd.openxmlformats-officedocument.presentationml.presentation", @"pptx", nil];
    NSString* type = [types objectForKey:[[name pathExtension] lowercaseString]];
    return type ? type : @"";
}

static BOOL acceptsType(NSArray* accepted, NSString* type, NSString* name)
{
    if (![accepted count])
        return YES;
    for (NSString* item in accepted) {
        if ([item hasPrefix:@"."] ? [[name lowercaseString] hasSuffix:item] : [item isEqualToString:type] || [item isEqualToString:@"*/*"]
            || ([item hasSuffix:@"/*"] && [type hasPrefix:[item substringToIndex:[item length] - 1]]))
            return YES;
    }
    return NO;
}

static BOOL acceptsKind(NSArray* accepted, NSString* kind)
{
    if (![accepted count])
        return YES;
    for (NSString* item in accepted) {
        NSString* type = [item hasPrefix:@"."] ? typeForName([@"file" stringByAppendingString:item]) : item;
        if ([type hasPrefix:kind] || [type isEqualToString:@"*/*"])
            return YES;
    }
    return NO;
}

@implementation MHPickedFile

@synthesize path = _path;
@synthesize name = _name;
@synthesize type = _type;
@synthesize modified = _modified;
@synthesize temporary = _temporary;

- (id)initWithPath:(NSString*)path name:(NSString*)name type:(NSString*)type modified:(NSDate*)modified temporary:(BOOL)temporary
{
    if ((self = [super init])) {
        _path = [path copy];
        _name = [name copy];
        _type = [type copy];
        _modified = [modified retain];
        _temporary = temporary;
    }
    return self;
}

- (void)dealloc
{
    [_path release];
    [_name release];
    [_type release];
    [_modified release];
    [super dealloc];
}

+ (MHPickedFile*)fileWithPath:(NSString*)path name:(NSString*)name
{
    NSDate* modified = [[[NSFileManager defaultManager] attributesOfItemAtPath:path error:NULL] fileModificationDate];
    return [[[self alloc] initWithPath:path name:name type:typeForName(name) modified:modified ? modified : [NSDate date] temporary:NO] autorelease];
}

+ (MHPickedFile*)temporaryFileWithPath:(NSString*)path name:(NSString*)name type:(NSString*)type
{
    return [[[self alloc] initWithPath:path name:name type:type modified:[NSDate date] temporary:YES] autorelease];
}

@end

@interface MHFilePicker ()

- (void)openSource:(int)source;
- (void)hideSources;

@end

@implementation MHFilePicker

@synthesize delegate = _delegate;

- (id)initWithAccept:(NSString*)accept files:(NSArray*)files light:(BOOL)light
{
    if ((self = [super init])) {
        NSMutableArray* accepted = [NSMutableArray array];
        for (NSString* part in [[accept lowercaseString] componentsSeparatedByString:@","]) {
            NSString* item = [part stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if ([item length])
                [accepted addObject:item];
        }
        NSMutableArray* suitable = [NSMutableArray array];
        for (MHPickedFile* file in files) {
            if (acceptsType(accepted, file.type, file.name))
                [suitable addObject:file];
        }
        _files = [suitable copy];
        _light = light;
        _mediaTypes = [[NSMutableArray alloc] init];
        if (acceptsKind(accepted, @"image/"))
            [_mediaTypes addObject:kImageMedia];
        if (acceptsKind(accepted, @"video/"))
            [_mediaTypes addObject:kMovieMedia];
        _sources = [[NSMutableArray alloc] init];
    }
    return self;
}

- (void)dealloc
{
    _sourceView.delegate = nil;
    _camera.delegate = nil;
    _popover.delegate = nil;
    [_controller release];
    [_sourceView release];
    [_camera release];
    [_popover release];
    [_files release];
    [_sources release];
    [_mediaTypes release];
    [super dealloc];
}

- (NSArray*)mediaTypesForSource:(UIImagePickerControllerSourceType)source
{
    if (![UIImagePickerController isSourceTypeAvailable:source])
        return nil;
    if (![UIImagePickerController respondsToSelector:@selector(availableMediaTypesForSourceType:)])
        return [_mediaTypes containsObject:kImageMedia] ? [NSArray arrayWithObject:kImageMedia] : nil;
    NSMutableArray* types = [NSMutableArray array];
    NSArray* available = [UIImagePickerController availableMediaTypesForSourceType:source];
    for (NSString* type in _mediaTypes) {
        if ([available containsObject:type])
            [types addObject:type];
    }
    return [types count] ? types : nil;
}

- (void)finishWithFiles:(NSArray*)files
{
    if (_finished)
        return;
    _finished = YES;
    [_delegate filePicker:self didChooseFiles:files];
}

- (void)presentFromController:(UIViewController*)controller anchor:(CGRect)anchor capture:(BOOL)capture frontCamera:(BOOL)frontCamera
{
    _controller = [controller retain];
    _frontCamera = frontCamera;
    const CGRect bounds = controller.view.bounds;
    _anchor = CGRectIntersection(anchor, bounds);
    if (CGRectIsEmpty(_anchor))
        _anchor = CGRectMake(CGRectGetMidX(bounds), CGRectGetMidY(bounds), 1, 1);
    const BOOL camera = [self mediaTypesForSource:UIImagePickerControllerSourceTypeCamera] != nil;
    if (capture && camera) {
        [self openSource:kSourceCamera];
        return;
    }
    NSMutableArray* choices = [NSMutableArray array];
    if ([self mediaTypesForSource:UIImagePickerControllerSourceTypePhotoLibrary]) {
        [choices addObject:[MHChoice choiceWithTitle:NSLocalizedString(@"Photo library", nil) heading:NO enabled:YES chosen:NO]];
        [_sources addObject:[NSNumber numberWithInt:kSourceLibrary]];
    }
    if (camera) {
        [choices addObject:[MHChoice choiceWithTitle:[_mediaTypes containsObject:kMovieMedia] ? NSLocalizedString(@"Take photo or video", nil) : NSLocalizedString(@"Take photo", nil) heading:NO enabled:YES chosen:NO]];
        [_sources addObject:[NSNumber numberWithInt:kSourceCamera]];
    }
    if ([_files count] || ![_sources count]) {
        [choices addObject:[MHChoice choiceWithTitle:NSLocalizedString(@"Downloaded files", nil) heading:NO enabled:YES chosen:NO]];
        [_sources addObject:[NSNumber numberWithInt:kSourceFiles]];
    }
    if ([_sources count] == 1) {
        [self openSource:[[_sources lastObject] intValue]];
        return;
    }
    _sourceView = [[MHChoiceView alloc] initWithChoices:choices multiple:NO light:_light];
    _sourceView.delegate = self;
    [_sourceView presentInView:controller.view anchor:_anchor];
}

- (void)openSource:(int)source
{
    if (source == kSourceFiles) {
        [_delegate filePicker:self offerFiles:_files];
        return;
    }
    const UIImagePickerControllerSourceType type = source == kSourceCamera ? UIImagePickerControllerSourceTypeCamera : UIImagePickerControllerSourceTypePhotoLibrary;
    _camera = [[UIImagePickerController alloc] init];
    _camera.sourceType = type;
    if ([_camera respondsToSelector:@selector(setMediaTypes:)])
        _camera.mediaTypes = [self mediaTypesForSource:type];
    _camera.delegate = self;
    if (source == kSourceCamera && _frontCamera && [UIImagePickerController respondsToSelector:@selector(isCameraDeviceAvailable:)]
        && [UIImagePickerController isCameraDeviceAvailable:UIImagePickerControllerCameraDeviceFront])
        _camera.cameraDevice = UIImagePickerControllerCameraDeviceFront;
    if (source == kSourceLibrary && UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad) {
        _popover = [[UIPopoverController alloc] initWithContentViewController:_camera];
        _popover.delegate = self;
        [_popover presentPopoverFromRect:_anchor inView:_controller.view permittedArrowDirections:UIPopoverArrowDirectionAny animated:YES];
        return;
    }
    _presented = YES;
    [_controller presentModalViewController:_camera animated:YES];
}

- (void)closeCamera:(BOOL)animated
{
    _popover.delegate = nil;
    [_popover dismissPopoverAnimated:animated];
    if (_presented)
        [_controller dismissModalViewControllerAnimated:animated];
    _presented = NO;
}

- (void)dismiss
{
    _delegate = nil;
    _finished = YES;
    [self hideSources];
    [self closeCamera:NO];
}

- (void)hideSources
{
    _sourceView.delegate = nil;
    [_sourceView dismiss];
    [_sourceView autorelease];
    _sourceView = nil;
}

- (void)choiceView:(MHChoiceView*)choiceView didFinishAccepted:(BOOL)accepted
{
    NSNumber* position = accepted ? [[choiceView chosenPositions] lastObject] : nil;
    [self hideSources];
    if (position)
        [self openSource:[[_sources objectAtIndex:[position unsignedIntegerValue]] intValue]];
    else
        [self finishWithFiles:nil];
}

- (void)popoverControllerDidDismissPopover:(UIPopoverController*)popoverController
{
    [self finishWithFiles:nil];
}

- (void)imagePickerControllerDidCancel:(UIImagePickerController*)picker
{
    [self closeCamera:YES];
    [self finishWithFiles:nil];
}

- (void)imagePickerController:(UIImagePickerController*)picker didFinishPickingMediaWithInfo:(NSDictionary*)info
{
    [self closeCamera:YES];
    if ([[info objectForKey:UIImagePickerControllerMediaType] isEqualToString:kMovieMedia]) {
        NSString* path = [[info objectForKey:UIImagePickerControllerMediaURL] path];
        MHPickedFile* movie = path ? [MHPickedFile temporaryFileWithPath:path name:[path lastPathComponent] type:typeForName(path)] : nil;
        [self finishWithFiles:movie ? [NSArray arrayWithObject:movie] : nil];
        return;
    }
    UIImage* image = [info objectForKey:UIImagePickerControllerOriginalImage];
    NSString* original = [[[info objectForKey:UIImagePickerControllerReferenceURL] pathExtension] lowercaseString];
    [self finishWithImage:image lossless:[original isEqualToString:@"png"]];
}

#if __IPHONE_OS_VERSION_MIN_REQUIRED < 30000
- (void)imagePickerController:(UIImagePickerController*)picker didFinishPickingImage:(UIImage*)image editingInfo:(NSDictionary*)info
{
    [self closeCamera:YES];
    [self finishWithImage:image lossless:NO];
}
#endif

- (void)finishWithImage:(UIImage*)image lossless:(BOOL)lossless
{
    NSString* extension = lossless ? @"png" : @"jpg";
    CFUUIDRef identifier = CFUUIDCreate(kCFAllocatorDefault);
    NSString* unique = [(NSString*)CFUUIDCreateString(kCFAllocatorDefault, identifier) autorelease];
    CFRelease(identifier);
    NSString* path = [NSTemporaryDirectory() stringByAppendingPathComponent:[unique stringByAppendingPathExtension:extension]];
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSAutoreleasePool* pool = [[NSAutoreleasePool alloc] init];
        NSData* contents = lossless ? UIImagePNGRepresentation(image) : UIImageJPEGRepresentation(image, kPhotoQuality);
        const BOOL written = [contents length] && [contents writeToFile:path atomically:YES];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (_finished && written)
                [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
            MHPickedFile* photo = [MHPickedFile temporaryFileWithPath:path name:[@"image" stringByAppendingPathExtension:extension] type:typeForName(path)];
            [self finishWithFiles:written ? [NSArray arrayWithObject:photo] : nil];
        });
        [pool release];
    });
}

@end
