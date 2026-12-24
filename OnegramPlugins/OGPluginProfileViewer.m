#import "OGPluginProfileViewer.h"

#if OG_PLUGINS_AVAILABLE

#import "OGPlugins.h"

#import "OGPluginSceneView.h"
#import <ImageIO/ImageIO.h>
#import <QuartzCore/QuartzCore.h>
#import <math.h>
#import <stdlib.h>
#import "../Telegraph/OGStickerWorker.h"

@interface OGPluginProfileViewer ()

@property (nonatomic, strong) NSArray *sources;
@property (nonatomic, strong) NSDictionary *labels;
@property (nonatomic, strong) UIScrollView *pages;
@property (nonatomic, strong) NSMutableDictionary *visiblePages;
@property (nonatomic, strong) UIButton *saveButton;
@property (nonatomic) NSUInteger selected;
@property (nonatomic) NSUInteger generation;
@property (nonatomic) BOOL closed;
@property (nonatomic) BOOL saving;
@property (nonatomic) CGFloat pageWidth;

- (void)showPage:(NSUInteger)index;
- (void)updatePages;
- (void)doubleTapped:(UITapGestureRecognizer *)recognizer;
- (void)saveCurrent;

@end

@implementation OGPluginProfileViewer

+ (instancetype)presentMedia:(NSArray *)sources atIndex:(NSUInteger)index labels:(NSDictionary *)labels
{
    if (![NSThread isMainThread] || ![sources isKindOfClass:[NSArray class]] || sources.count == 0 || sources.count > 32 || index >= sources.count)
        return nil;
    NSMutableArray *validatedSources = [[NSMutableArray alloc] initWithCapacity:sources.count];
    for (NSDictionary *source in sources)
    {
        if (![source isKindOfClass:[NSDictionary class]])
            return nil;
        NSString *path = source[@"path"];
        if (![path isKindOfClass:[NSString class]] || ![path isAbsolutePath])
            return nil;
        NSString *resolved = OGPythonAuditReadablePath(path);
        if (resolved == nil || ![[NSFileManager defaultManager] fileExistsAtPath:resolved])
            return nil;
        NSMutableDictionary *updated = [source mutableCopy];
        updated[@"path"] = resolved;
        [validatedSources addObject:updated];
    }
    UIWindow *window = [UIApplication sharedApplication].keyWindow;
    UIViewController *presenter = window.rootViewController;
    if (presenter == nil)
        return nil;
    while (presenter.presentedViewController != nil)
        presenter = presenter.presentedViewController;
    OGPluginProfileViewer *viewer = [[OGPluginProfileViewer alloc] init];
    viewer.sources = validatedSources;
    viewer.labels = [labels isKindOfClass:[NSDictionary class]] ? [labels copy] : @{};
    viewer.selected = index;
    viewer.modalPresentationStyle = UIModalPresentationFullScreen;
    [presenter presentViewController:viewer animated:YES completion:nil];
    return viewer;
}

- (void)loadView
{
    UIView *root = [[UIView alloc] initWithFrame:[UIScreen mainScreen].bounds];
    root.backgroundColor = [UIColor blackColor];
    self.view = root;
    _visiblePages = [[NSMutableDictionary alloc] init];
    UIScrollView *pages = [[UIScrollView alloc] initWithFrame:root.bounds];
    pages.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    pages.pagingEnabled = YES;
    pages.showsHorizontalScrollIndicator = NO;
    pages.delegate = self;
    [root addSubview:pages];
    _pages = pages;
    UIButton *closeButton = [UIButton buttonWithType:UIButtonTypeCustom];
    closeButton.frame = CGRectMake(12, 20, 70, 44);
    closeButton.autoresizingMask = UIViewAutoresizingFlexibleRightMargin;
    [closeButton setTitle:(_labels[@"close"] != nil ? _labels[@"close"] : @"Close") forState:UIControlStateNormal];
    [closeButton addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];
    [root addSubview:closeButton];
    UIButton *saveButton = [UIButton buttonWithType:UIButtonTypeCustom];
    saveButton.frame = CGRectMake(40, root.bounds.size.height - 70, root.bounds.size.width - 80, 48);
    saveButton.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
    saveButton.layer.cornerRadius = 24;
    saveButton.backgroundColor = [UIColor colorWithRed:.19 green:.47 blue:.85 alpha:1];
    [saveButton setTitle:(_labels[@"save"] != nil ? _labels[@"save"] : @"Save to Photos") forState:UIControlStateNormal];
    [saveButton addTarget:self action:@selector(saveCurrent) forControlEvents:UIControlEventTouchUpInside];
    [root addSubview:saveButton];
    _saveButton = saveButton;
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    [self updatePages];
}

- (void)viewDidLayoutSubviews
{
    [super viewDidLayoutSubviews];
    CGFloat width = MAX(1, _pages.bounds.size.width);
    CGFloat height = MAX(1, _pages.bounds.size.height);
    _pages.contentSize = CGSizeMake(width * _sources.count, height);
    if (fabs(_pageWidth - width) > .5)
    {
        _pages.contentOffset = CGPointMake(width * _selected, 0);
        _pageWidth = width;
    }
    for (NSNumber *key in _visiblePages)
    {
        UIScrollView *zoom = _visiblePages[key];
        zoom.frame = CGRectMake(key.unsignedIntegerValue * width, 0, width, height);
        UIView *media = [zoom viewWithTag:9001];
        media.frame = zoom.bounds;
    }
}

- (void)showPage:(NSUInteger)index
{
    if (index >= _sources.count || _visiblePages[@(index)] != nil)
        return;
    CGRect bounds = CGRectMake(_pages.bounds.size.width * index, 0, _pages.bounds.size.width, _pages.bounds.size.height);
    UIScrollView *zoom = [[UIScrollView alloc] initWithFrame:bounds];
    zoom.minimumZoomScale = 1;
    zoom.maximumZoomScale = 4;
    zoom.panGestureRecognizer.enabled = NO;
    zoom.delegate = self;
    zoom.showsHorizontalScrollIndicator = NO;
    zoom.showsVerticalScrollIndicator = NO;
    NSDictionary *source = _sources[index];
    NSString *format = [source[@"format"] lowercaseString];
    UIView *media = nil;
    if ([@[@"gif", @"webp", @"apng", @"tgs", @"webm"] containsObject:format])
    {
        NSDictionary *description = @{ @"size": @[@(bounds.size.width), @(bounds.size.height)],
                                        @"layers": @[@{ @"kind": @"image", @"path": source[@"path"],
                                                       @"format": format, @"fit": @"contain",
                                                       @"frame": @[@0, @0, @(bounds.size.width), @(bounds.size.height)] }] };
        media = [OGPluginSceneView viewWithDescription:description];
    }
    else
    {
        UIImageView *imageView = [[UIImageView alloc] initWithFrame:zoom.bounds];
        imageView.contentMode = UIViewContentModeScaleAspectFit;
        NSString *path = source[@"path"];
        NSUInteger generation = _generation;
        __weak OGPluginProfileViewer *weakSelf = self;
        [[OGStickerWorker preparationWorker] perform:^{
            CGImageSourceRef sourceImage = CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:path], NULL);
            if (sourceImage == NULL)
                return;
            NSDictionary *options = @{ (id)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
                                       (id)kCGImageSourceThumbnailMaxPixelSize: @1440,
                                       (id)kCGImageSourceCreateThumbnailWithTransform: @YES };
            CGImageRef pixels = CGImageSourceCreateThumbnailAtIndex(sourceImage, 0, (__bridge CFDictionaryRef)options);
            CFRelease(sourceImage);
            UIImage *picture = pixels == NULL ? nil : [UIImage imageWithCGImage:pixels];
            if (pixels != NULL)
                CGImageRelease(pixels);
            dispatch_async(dispatch_get_main_queue(), ^{
                OGPluginProfileViewer *strongSelf = weakSelf;
                if (strongSelf != nil && !strongSelf.closed && strongSelf.generation == generation)
                    imageView.image = picture;
            });
        }];
        media = imageView;
    }
    media.tag = 9001;
    media.frame = zoom.bounds;
    media.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [zoom addSubview:media];
    UITapGestureRecognizer *doubleTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(doubleTapped:)];
    doubleTap.numberOfTapsRequired = 2;
    [zoom addGestureRecognizer:doubleTap];
    [_pages addSubview:zoom];
    _visiblePages[@(index)] = zoom;
}

- (void)updatePages
{
    if (_closed || _sources.count == 0)
        return;
    NSUInteger position = MIN(_sources.count - 1, (NSUInteger)floor((_pages.contentOffset.x + _pages.bounds.size.width / 2) / MAX(1, _pages.bounds.size.width)));
    _selected = position;
    NSString *format = [_sources[position][@"format"] lowercaseString];
    BOOL animated = [@[@"gif", @"apng", @"webp", @"tgs", @"webm"] containsObject:format];
    NSString *saveTitle = animated ? _labels[@"saveFrame"] : _labels[@"save"];
    if (saveTitle == nil)
        saveTitle = animated ? @"Save Frame" : @"Save to Photos";
    [_saveButton setTitle:saveTitle forState:UIControlStateNormal];
    for (NSUInteger index = position > 0 ? position - 1 : position; index < MIN(_sources.count, position + 2); index++)
        [self showPage:index];
    for (NSNumber *key in [_visiblePages allKeys])
    {
        if (labs((long)key.unsignedIntegerValue - (long)position) > 1)
        {
            UIScrollView *zoom = _visiblePages[key];
            UIView *media = [zoom viewWithTag:9001];
            if ([media isKindOfClass:[OGPluginSceneView class]])
                [(OGPluginSceneView *)media stop];
            [zoom removeFromSuperview];
            [_visiblePages removeObjectForKey:key];
        }
    }
}

- (UIView *)viewForZoomingInScrollView:(UIScrollView *)scrollView
{
    return scrollView == _pages ? nil : [scrollView viewWithTag:9001];
}

- (void)scrollViewDidEndDecelerating:(UIScrollView *)scrollView
{
    if (scrollView == _pages)
        [self updatePages];
}

- (void)scrollViewDidZoom:(UIScrollView *)scrollView
{
    if (scrollView != _pages)
        scrollView.panGestureRecognizer.enabled = scrollView.zoomScale > 1.01;
}

- (void)doubleTapped:(UITapGestureRecognizer *)recognizer
{
    UIScrollView *zoom = (UIScrollView *)recognizer.view;
    if (zoom.zoomScale > 1.01)
        [zoom setZoomScale:1 animated:YES];
    else
    {
        CGPoint center = [recognizer locationInView:[zoom viewWithTag:9001]];
        CGRect target = CGRectMake(center.x - zoom.bounds.size.width / 4,
                                   center.y - zoom.bounds.size.height / 4,
                                   zoom.bounds.size.width / 2, zoom.bounds.size.height / 2);
        [zoom zoomToRect:target animated:YES];
    }
}

- (void)saveCurrent
{
    if (_saving || _closed)
        return;
    NSDictionary *source = _sources[_selected];
    NSString *format = [source[@"format"] lowercaseString];
    if ([@[@"png", @"jpg", @"jpeg"] containsObject:format])
    {
        _saving = YES;
        _saveButton.enabled = NO;
        NSString *path = source[@"path"];
        NSUInteger generation = _generation;
        __weak OGPluginProfileViewer *weakSelf = self;
        [[OGStickerWorker preparationWorker] perform:^{
            UIImage *picture = [UIImage imageWithContentsOfFile:path];
            dispatch_async(dispatch_get_main_queue(), ^{
                OGPluginProfileViewer *strongSelf = weakSelf;
                if (strongSelf == nil || strongSelf.closed || strongSelf.generation != generation)
                    return;
                if (picture != nil)
                    UIImageWriteToSavedPhotosAlbum(picture, strongSelf, @selector(image:didFinishSavingWithError:contextInfo:), NULL);
                else
                    [strongSelf image:nil didFinishSavingWithError:[NSError errorWithDomain:@"OnegramProfileViewer" code:1 userInfo:nil] contextInfo:NULL];
            });
        }];
        return;
    }
    UIScrollView *zoom = _visiblePages[@(_selected)];
    UIView *media = [zoom viewWithTag:9001];
    if (media == nil)
        return;
    CGSize size = media.bounds.size;
    UIGraphicsBeginImageContextWithOptions(size, NO, 1);
    CGContextRef context = UIGraphicsGetCurrentContext();
    [media.layer renderInContext:context];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    if (image != nil)
    {
        _saving = YES;
        _saveButton.enabled = NO;
        UIImageWriteToSavedPhotosAlbum(image, self, @selector(image:didFinishSavingWithError:contextInfo:), NULL);
    }
}

- (void)image:(UIImage *)image didFinishSavingWithError:(NSError *)error contextInfo:(void *)context
{
    _saving = NO;
    _saveButton.enabled = YES;
    if (error != nil && !_closed)
    {
        UIAlertView *alert = [[UIAlertView alloc] initWithTitle:(_labels[@"error"] != nil ? _labels[@"error"] : @"Unable to save")
                                                    message:error.localizedDescription delegate:nil
                                          cancelButtonTitle:(_labels[@"ok"] != nil ? _labels[@"ok"] : @"OK") otherButtonTitles:nil];
        [alert show];
    }
}

- (void)close
{
    if (_closed)
        return;
    _closed = YES;
    _generation++;
    for (UIScrollView *zoom in _visiblePages.allValues)
    {
        UIView *media = [zoom viewWithTag:9001];
        if ([media isKindOfClass:[OGPluginSceneView class]])
            [(OGPluginSceneView *)media stop];
    }
    [_visiblePages removeAllObjects];
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end

#endif
