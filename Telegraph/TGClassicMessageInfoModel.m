#import "TGClassicMessageInfoModel.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGModernClockProgressViewModel.h"
#import "TGModernDateViewModel.h"
#import "TGModernImageViewModel.h"
#import "TGPresentation.h"

static const CGFloat TGClassicMessageInfoHeight = 21.0f;
static const CGFloat TGClassicMessageInfoTextBaseline = 11.0f;
static const CGFloat TGClassicMessageInfoEditedSpacing = 4.0f;
static const CGFloat TGClassicMessageInfoSecondCheckOffset = 4.0f;

@interface TGClassicMessageInfoModel ()
{
    bool _outgoing;
    bool _concealed;
    TGClassicMessageInfoState _state;
    NSString *_dateText;
    NSString *_editedText;
    
    TGModernImageViewModel *_backgroundModel;
    TGModernDateViewModel *_dateModel;
    TGModernDateViewModel *_editedModel;
    TGModernImageViewModel *_firstCheckModel;
    TGModernImageViewModel *_secondCheckModel;
    
    CGRect _anchorFrame;
    CGFloat _containerWidth;
}

@end

@implementation TGClassicMessageInfoModel

+ (CGFloat)reservedWidthForTextWidth:(CGFloat)textWidth outgoing:(bool)outgoing
{
    return textWidth + (outgoing ? 31.0f + TGRetinaPixel : 18.0f);
}

+ (CGRect)frameForTextWidth:(CGFloat)textWidth outgoing:(bool)outgoing besideFrame:(CGRect)frame
{
    CGFloat originY = CGRectGetMaxY(frame) - 25.0f - TGRetinaPixel;
    if (outgoing)
        return CGRectMake(CGRectGetMinX(frame) - [self reservedWidthForTextWidth:textWidth outgoing:true], originY, textWidth + 29.0f, TGClassicMessageInfoHeight);
    return CGRectMake(CGRectGetMaxX(frame) + 2.0f, originY, textWidth + 16.0f, TGClassicMessageInfoHeight);
}

+ (CGPoint)textOriginForOutgoing:(bool)outgoing
{
    return CGPointMake(outgoing ? 5.0f : 10.0f, 3.0f + TGRetinaPixel);
}

+ (CGRect)textFrameForSize:(CGSize)size originX:(CGFloat)originX outgoing:(bool)outgoing
{
    CGFloat baseline = [self textOriginForOutgoing:outgoing].y + TGClassicMessageInfoTextBaseline;
    return CGRectMake(originX, baseline - size.height, size.width, size.height);
}

- (instancetype)initWithContext:(TGModernViewContext *)context outgoing:(bool)outgoing
{
    self = [super initWithContext:context];
    if (self != nil)
    {
        _outgoing = outgoing;
        self.viewUserInteractionDisabled = true;
        
        TGPresentation *presentation = context.presentation;
        UIColor *textColor = outgoing ? presentation.pallete.chatOutgoingDateColor : presentation.pallete.chatIncomingDateColor;
        if ([TGPresentation classicTelegramArtworkStyle])
            textColor = UIColorRGB(0x232d37);
        
        _backgroundModel = [[TGModernImageViewModel alloc] initWithImage:[presentation.images classicMessageInfoBackgroundImageOutgoing:outgoing]];
        [self addSubmodel:_backgroundModel];
        
        _dateModel = [[TGModernDateViewModel alloc] initWithText:@"" textColor:textColor daytimeVariant:0];
        [self addSubmodel:_dateModel];
        
        _editedModel = [[TGModernDateViewModel alloc] initWithText:@"" textColor:textColor daytimeVariant:0];
        [self addSubmodel:_editedModel];
        
        if (outgoing)
        {
            _secondCheckModel = [[TGModernImageViewModel alloc] initWithImage:presentation.images.chatReadIcon];
            [self addSubmodel:_secondCheckModel];
            
            _firstCheckModel = [[TGModernImageViewModel alloc] initWithImage:presentation.images.chatDeliveredIcon];
            [self addSubmodel:_firstCheckModel];
            
            _clockModel = [[TGModernClockProgressViewModel alloc] initWithType:TGModernClockProgressTypeOutgoingClock];
            _clockModel.presentation = presentation;
        }
        [self applyState];
    }
    return self;
}

- (void)applyState
{
    self.hidden = _concealed;
    _firstCheckModel.hidden = _state != TGClassicMessageInfoStateDelivered && _state != TGClassicMessageInfoStateRead;
    _secondCheckModel.hidden = _state != TGClassicMessageInfoStateRead;
    _clockModel.hidden = _concealed || _state != TGClassicMessageInfoStatePending;
}

- (void)setDateText:(NSString *)dateText editedText:(NSString *)editedText state:(TGClassicMessageInfoState)state concealed:(bool)concealed
{
    if (TGStringCompare(_dateText, dateText) && TGStringCompare(_editedText, editedText) && _state == state && _concealed == concealed)
        return;
    
    _dateText = dateText;
    _editedText = editedText;
    _state = state;
    _concealed = concealed;
    [_dateModel setText:dateText daytimeVariant:0];
    [_editedModel setText:editedText daytimeVariant:0];
    [self applyState];
    
    [self setNeedsSubmodelContentsUpdate];
    if (_containerWidth > FLT_EPSILON)
        [self layoutBesideFrame:_anchorFrame containerWidth:_containerWidth];
}

- (CGFloat)textWidth
{
    CGFloat editedWidth = _editedText.length == 0 ? 0.0f : _editedModel.frame.size.width + TGClassicMessageInfoEditedSpacing;
    return CGCeil(_dateModel.frame.size.width + editedWidth);
}

- (CGFloat)reservedWidth
{
    return [TGClassicMessageInfoModel reservedWidthForTextWidth:[self textWidth] outgoing:_outgoing];
}

- (void)layoutBesideFrame:(CGRect)frame containerWidth:(CGFloat)containerWidth
{
    _anchorFrame = frame;
    _containerWidth = containerWidth;
    
    CGFloat textWidth = [self textWidth];
    CGRect infoFrame = [TGClassicMessageInfoModel frameForTextWidth:textWidth outgoing:_outgoing besideFrame:frame];
    if (_outgoing)
        infoFrame.origin.x = MAX(2.0f, infoFrame.origin.x);
    else
        infoFrame.origin.x = MIN(containerWidth - infoFrame.size.width - 2.0f, infoFrame.origin.x);
    
    if (!CGSizeEqualToSize(self.frame.size, infoFrame.size))
        [self setNeedsSubmodelContentsUpdate];
    self.frame = infoFrame;
    
    CGPoint textOrigin = [TGClassicMessageInfoModel textOriginForOutgoing:_outgoing];
    CGFloat dateRight = textOrigin.x + textWidth;
    CGSize dateSize = _dateModel.frame.size;
    CGSize checkSize = _firstCheckModel.image.size;
    _backgroundModel.frame = CGRectMake(0.0f, 0.0f, infoFrame.size.width, infoFrame.size.height);
    _editedModel.frame = [TGClassicMessageInfoModel textFrameForSize:_editedModel.frame.size originX:textOrigin.x outgoing:_outgoing];
    _dateModel.frame = [TGClassicMessageInfoModel textFrameForSize:dateSize originX:dateRight - dateSize.width outgoing:_outgoing];
    _firstCheckModel.frame = CGRectMake(dateRight + 1.0f, textOrigin.y + 1.0f + TGRetinaPixel, checkSize.width, checkSize.height);
    _secondCheckModel.frame = CGRectOffset(_firstCheckModel.frame, TGClassicMessageInfoSecondCheckOffset, 0.0f);
    _clockModel.frame = CGRectMake(infoFrame.origin.x + dateRight + 1.0f, infoFrame.origin.y + textOrigin.y - 1.0f, 15.0f, 15.0f);
    
    [self updateSubmodelContentsIfNeeded];
}

@end
