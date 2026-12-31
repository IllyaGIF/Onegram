#import "TGMediaPickerCell.h"
#import "LegacyComponentsInternal.h"
#import "TGImageView.h"

#import "TGMediaSelectionContext.h"
#import "TGMediaEditingContext.h"

#import "TGModernGalleryTransitionView.h"

#import "TGMediaAssetsController.h"
#import <QuartzCore/QuartzCore.h>

@interface TGMediaPickerCell () <TGModernGalleryTransitionView>
{
    SMetaDisposable *_itemSelectedDisposable;
    SMetaDisposable *_itemSpoilerDisposable;
    UIView *_spoilerView;
}
@end

static UIImage *TGMediaPickerSpoilerPattern()
{
    static UIImage *image = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        const CGFloat side = 64.0f;
        const CGFloat speckle = 1.5f;
        UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), false, 0.0f);
        CGContextRef context = UIGraphicsGetCurrentContext();
        CGContextSetFillColorWithColor(context, [UIColor colorWithWhite:0.25f alpha:0.75f].CGColor);
        CGContextFillRect(context, CGRectMake(0.0f, 0.0f, side, side));
        uint32_t seed = 0x5eed1u;
        for (int i = 0; i < 220; i++)
        {
            seed = seed * 1103515245u + 12345u;
            CGFloat x = (CGFloat)((seed >> 8) % 125) / 2.0f;
            seed = seed * 1103515245u + 12345u;
            CGFloat y = (CGFloat)((seed >> 8) % 125) / 2.0f;
            seed = seed * 1103515245u + 12345u;
            CGFloat alpha = 0.35f + (CGFloat)((seed >> 8) % 60) / 100.0f;
            CGContextSetFillColorWithColor(context, [UIColor colorWithWhite:1.0f alpha:alpha].CGColor);
            CGContextFillEllipseInRect(context, CGRectMake(x, y, speckle, speckle));
        }
        image = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
    });
    return image;
}

@implementation TGMediaPickerCell

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.clipsToBounds = true;
        self.backgroundColor = [UIColor whiteColor];
        self.layer.zPosition = -1.0f;
        
        _imageView = [[TGImageView alloc] initWithFrame:CGRectMake(0, 0, frame.size.width, frame.size.height)];
        _imageView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _imageView.contentMode = UIViewContentModeScaleAspectFill;
        _imageView.clipsToBounds = true;
        [self addSubview:_imageView];
        
        if (iosMajorVersion() >= 11)
            _imageView.accessibilityIgnoresInvertColors = true;
    }
    return self;
}

- (void)setPallete:(TGMediaAssetsPallete *)pallete
{
    if (pallete == nil || _pallete == pallete)
        return;
    
    _pallete = pallete;
    self.backgroundColor = pallete.backgroundColor;
}

- (void)dealloc
{
    [_itemSelectedDisposable dispose];
    [_itemSpoilerDisposable dispose];
}

- (void)setItem:(NSObject *)item signal:(SSignal *)signal
{
    _item = item;
    
    if (self.selectionContext != nil)
    {
        if (_checkButton == nil)
        {
            _checkButton = [[TGCheckButtonView alloc] initWithStyle:TGCheckButtonStyleMedia];
            [_checkButton addTarget:self action:@selector(checkButtonPressed) forControlEvents:UIControlEventTouchUpInside];
            [self addSubview:_checkButton];
            
            if (iosMajorVersion() >= 11)
                _checkButton.accessibilityIgnoresInvertColors = true;
        }
        
        if (_itemSelectedDisposable == nil)
            _itemSelectedDisposable = [[SMetaDisposable alloc] init];
        
        __weak TGMediaPickerCell *weakSelf = self;
        [self setChecked:[self.selectionContext isItemSelected:(id<TGMediaSelectableItem>)item] animated:false];
        [_itemSelectedDisposable setDisposable:[[self.selectionContext itemInformativeSelectedSignal:(id<TGMediaSelectableItem>)item] startWithNext:^(TGMediaSelectionChange *next)
        {
            __strong TGMediaPickerCell *strongSelf = weakSelf;
            if (strongSelf == nil)
                return;
            
            if (next.sender != strongSelf->_checkButton)
                [strongSelf setChecked:next.selected animated:next.animated];
        }]];
    }
    
    [self updateSpoilerObservation];
    
    if (_item == nil)
    {
        [_imageView reset];
        return;
    }
    
    [_imageView setSignal:signal];
}

- (void)updateSpoilerObservation
{
    if (!self.editingContext.spoilersAllowed || ![_item conformsToProtocol:@protocol(TGMediaEditableItem)])
    {
        [_itemSpoilerDisposable setDisposable:nil];
        [self setCoveredBySpoiler:false];
        return;
    }
    
    if (_itemSpoilerDisposable == nil)
        _itemSpoilerDisposable = [[SMetaDisposable alloc] init];
    
    __weak TGMediaPickerCell *weakSelf = self;
    [_itemSpoilerDisposable setDisposable:[[self.editingContext spoilerSignalForItem:(NSObject<TGMediaEditableItem> *)_item] startWithNext:^(NSNumber *hasSpoiler)
    {
        __strong TGMediaPickerCell *strongSelf = weakSelf;
        [strongSelf setCoveredBySpoiler:hasSpoiler.boolValue];
    }]];
}

- (void)setCoveredBySpoiler:(bool)covered
{
    if (covered && _spoilerView == nil)
    {
        _spoilerView = [[UIView alloc] initWithFrame:_imageView.bounds];
        _spoilerView.userInteractionEnabled = false;
        _spoilerView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _spoilerView.backgroundColor = [UIColor colorWithPatternImage:TGMediaPickerSpoilerPattern()];
        _spoilerView.opaque = false;
        [_imageView addSubview:_spoilerView];
    }
    _spoilerView.hidden = !covered;
}

- (void)checkButtonPressed
{
    id<TGMediaSelectableItem> selectableItem = (id<TGMediaSelectableItem>)self.item;
    if (![(id)selectableItem conformsToProtocol:@protocol(TGMediaSelectableItem)] || selectableItem.uniqueIdentifier.length == 0)
        return;
    
    [_checkButton setSelected:!_checkButton.selected animated:true];
    [self.selectionContext setItem:selectableItem selected:_checkButton.selected animated:false sender:_checkButton];
}

- (void)setChecked:(bool)checked animated:(bool)animated
{
    [_checkButton setSelected:checked animated:animated];
}

- (void)prepareForReuse
{
    [super prepareForReuse];
    [_imageView reset];
}

- (void)setHidden:(bool)hidden animated:(bool)animated
{
    if (hidden == self.imageView.hidden)
        return;
    
    self.imageView.hidden = hidden;
    
    if (animated)
    {
        if (!hidden)
        {
            for (UIView *view in self.subviews)
            {
                if (view != self.imageView)
                    view.alpha = 0.0f;
            }
        }
        
        [UIView animateWithDuration:0.2 animations:^
        {
            if (!hidden)
            {
                for (UIView *view in self.subviews)
                {
                    if (view != self.imageView)
                        view.alpha = 1.0f;
                }
            }
        }];
    }
    else
    {
        for (UIView *view in self.subviews)
        {
            if (view != self.imageView)
                view.alpha = hidden ? 0.0f : 1.0f;
        }
    }
}

- (UIImage *)transitionImage
{
    if (fabs(self.imageView.image.size.width - self.imageView.image.size.height) > FLT_EPSILON)
    {
        CGFloat scale = 1.0f;
        CGSize scaledBoundsSize = CGSizeZero;
        CGSize scaledImageSize = CGSizeZero;
        
        if (self.imageView.image.size.width > self.imageView.image.size.height)
        {
            scale = self.frame.size.height / self.imageView.image.size.height;
            scaledBoundsSize = CGSizeMake(self.frame.size.width / scale, self.imageView.image.size.height);
            
            scaledImageSize = CGSizeMake(self.imageView.image.size.width * scale, self.imageView.image.size.height * scale);
            
            if (scaledImageSize.width < self.frame.size.width)
            {
                scale = self.frame.size.width / self.imageView.image.size.width;
                scaledBoundsSize = CGSizeMake(self.imageView.image.size.width, self.frame.size.height / scale);
            }
        }
        else
        {
            scale = self.frame.size.width / self.imageView.image.size.width;
            scaledBoundsSize = CGSizeMake(self.imageView.image.size.width, self.frame.size.height / scale);
            
            scaledImageSize = CGSizeMake(self.imageView.image.size.width * scale, self.imageView.image.size.height * scale);
            
            if (scaledImageSize.width < self.frame.size.width)
            {
                scale = self.frame.size.height / self.imageView.image.size.height;
                scaledBoundsSize = CGSizeMake(self.frame.size.width / scale, self.imageView.image.size.height);
            }
        }
        
        UIGraphicsBeginImageContextWithOptions(CGSizeMake(self.frame.size.width, self.frame.size.height), true, 0.0f);
        CGContextRef context = UIGraphicsGetCurrentContext();
        CGContextScaleCTM(context, scale, scale);
        [self.imageView.image drawInRect:CGRectMake((scaledBoundsSize.width - self.imageView.image.size.width) / 2,
                                                    (scaledBoundsSize.height - self.imageView.image.size.height) / 2,
                                                    self.imageView.image.size.width,
                                                    self.imageView.image.size.height)];
        UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
        
        return image;
    }
    
    return self.imageView.image;
}

- (void)layoutSubviews
{
    CGAffineTransform transform = _imageView.transform;
    _imageView.transform = CGAffineTransformIdentity;
    _imageView.frame = self.bounds;
    _imageView.transform = transform;
    
    _checkButton.frame = (CGRect){ { self.frame.size.width - _checkButton.frame.size.width - 2, 2 }, _checkButton.frame.size };
}

@end
