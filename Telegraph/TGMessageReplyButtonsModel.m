#import "TGMessageReplyButtonsModel.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGModernButtonViewModel.h"

#import "TGModernView.h"
#import "TGModernViewContext.h"

#import "TGPresentation.h"
#import "TGOnegramPressedButtons.h"
#import "TGOnegramSettings.h"
#import "../OnegramPlatform/OGPlatformText.h"

static NSString *const TGReplyButtonStarSymbol = @"\u2B50";

static NSString *TGReplyButtonStarTitle(NSString *title) {
    NSString *result = [title stringByReplacingOccurrencesOfString:@"\u2B50\uFE0F" withString:TGReplyButtonStarSymbol];
    return [result stringByReplacingOccurrencesOfString:@"XTR" withString:TGReplyButtonStarSymbol];
}

static UIImage *TGReplyButtonStarTitleImage(NSString *title, UIFont *font, UIColor *color, CGFloat maxWidth) {
    NSArray *parts = [title componentsSeparatedByString:TGReplyButtonStarSymbol];
    CGFloat fontSize = font.pointSize;
    CGFloat starSide = 0.0f;
    CGFloat width = 0.0f;
    CGFloat lineHeight = 0.0f;
    while (true) {
        starSide = CGFloor(fontSize * 1.15f);
        width = (parts.count - 1) * (starSide + 2.0f);
        for (NSString *part in parts) {
            width += CGCeil(OGPlatformSingleLineTextSize(part, font).width);
        }
        lineHeight = CGCeil(OGPlatformSingleLineTextSize(@"0", font).height);
        if (width <= maxWidth || fontSize <= 10.0f) {
            break;
        }
        fontSize -= 1.0f;
        font = [font fontWithSize:fontSize];
    }
    
    CGSize size = CGSizeMake(CGCeil(MIN(width, maxWidth)), MAX(lineHeight, starSide));
    UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
    CGContextSetFillColorWithColor(UIGraphicsGetCurrentContext(), color.CGColor);
    UIImage *starImage = TGImageNamed(@"PaidMessageStar");
    CGFloat x = 0.0f;
    for (NSUInteger index = 0; index < parts.count; index++) {
        if (index != 0) {
            [starImage drawInRect:CGRectMake(x, CGFloor((size.height - starSide) / 2.0f), starSide, starSide)];
            x += starSide + 2.0f;
        }
        NSString *part = parts[index];
        [part drawAtPoint:CGPointMake(x, CGFloor((size.height - lineHeight) / 2.0f)) withFont:font];
        x += CGCeil(OGPlatformSingleLineTextSize(part, font).width);
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

@interface TGMessageReplyButtonsView : UIView <TGModernView> {
    
}

@property (nonatomic, strong) NSString *viewIdentifier;
@property (nonatomic, strong) NSString *viewStateIdentifier;

@end

@implementation TGMessageReplyButtonsView

- (void)willBecomeRecycled {
}

@end

@interface TGMessageReplyButtonsModel () {
    NSMutableArray *_buttons;
    NSMutableArray *_buttonTitles;
    NSMutableIndexSet *_starButtonIndices;
    id _pressedObserver;
    id _pressedSettingsObserver;
    
    TGModernViewContext *_context;
}

@property (nonatomic, strong) TGBotReplyMarkup *replyMarkup;

@end

@implementation TGMessageReplyButtonsModel

- (instancetype)initWithContext:(TGModernViewContext *)context {
    self = [super init];
    if (self != nil) {
        self.hasNoView = false;
        self.skipDrawInContext = true;
        
        _context = context;
        _buttons = [[NSMutableArray alloc] init];
        _buttonTitles = [[NSMutableArray alloc] init];
        _starButtonIndices = [[NSMutableIndexSet alloc] init];
    
        _buttonIndexInProgress = NSNotFound;
        
        __weak TGMessageReplyButtonsModel *weakSelf = self;
        _pressedObserver = [[NSNotificationCenter defaultCenter] addObserverForName:TGOnegramPressedButtonsDidChangeNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *notification)
        {
            __strong TGMessageReplyButtonsModel *strongSelf = weakSelf;
            if (strongSelf == nil)
                return;
            NSNumber *peerId = notification.userInfo[@"peerId"];
            NSNumber *messageId = notification.userInfo[@"mid"];
            if (peerId == nil || ([peerId longLongValue] == strongSelf->_pressedStatePeerId && [messageId intValue] == strongSelf->_pressedStateMessageId))
                [strongSelf updatePressedTitles];
        }];
        _pressedSettingsObserver = [[NSNotificationCenter defaultCenter] addObserverForName:TGOnegramSettingsDidChangeNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *notification)
        {
            __strong TGMessageReplyButtonsModel *strongSelf = weakSelf;
            if (strongSelf != nil && [notification.userInfo[TGOnegramSettingsChangedKey] isEqual:TGOnegramSettingMessagesRememberPressedButtons])
                [strongSelf updatePressedTitles];
        }];
    }
    return self;
}

- (void)dealloc {
    if (_pressedObserver != nil)
        [[NSNotificationCenter defaultCenter] removeObserver:_pressedObserver];
    if (_pressedSettingsObserver != nil)
        [[NSNotificationCenter defaultCenter] removeObserver:_pressedSettingsObserver];
}

- (NSString *)displayTitleForText:(NSString *)text index:(NSInteger)index {
    if ([TGOnegramPressedButtons isButtonPressedAtIndex:index text:text messageId:_pressedStateMessageId peerId:_pressedStatePeerId])
        return [@"\u2713 " stringByAppendingString:text ?: @""];
    return text;
}

- (void)updatePressedTitles {
    for (NSUInteger index = 0; index < _buttons.count && index < _buttonTitles.count; index++) {
        NSString *title = [self displayTitleForText:_buttonTitles[index] index:(NSInteger)index];
        TGModernButtonViewModel *button = _buttons[index];
        if ([_starButtonIndices containsIndex:index])
            [self setStarTitle:title button:button maxWidth:button.frame.size.width - 8.0f];
        else if (![button.title isEqualToString:title])
            button.title = title;
    }
}

- (void)setStarTitle:(NSString *)title button:(TGModernButtonViewModel *)button maxWidth:(CGFloat)maxWidth {
    button.accessibilityLabel = title;
    button.title = nil;
    button.image = TGReplyButtonStarTitleImage(title, button.font, button.titleColor, maxWidth);
}

- (Class)viewClass {
    return [TGMessageReplyButtonsView class];
}

- (void)setReplyMarkup:(TGBotReplyMarkup *)replyMarkup hasReceipt:(bool)hasReceipt {
    _replyMarkup = replyMarkup;
    
    while (_buttons.count != 0) {
        [self removeSubmodel:_buttons.lastObject viewStorage:nil];
        [_buttons removeLastObject];
    }
    [_buttonTitles removeAllObjects];
    [_starButtonIndices removeAllIndexes];
    
    __weak TGMessageReplyButtonsModel *weakSelf = self;
    NSInteger index = -1;
    NSUInteger rowIndex = 0;
    for (TGBotReplyMarkupRow *row in _replyMarkup.rows) {
        bool lastRow = rowIndex + 1 == _replyMarkup.rows.count;
        rowIndex++;
        NSUInteger columnIndex = 0;
        for (TGBotReplyMarkupButton *button in row.buttons) {
            index++;
            bool roundsBottomLeft = lastRow && columnIndex == 0;
            bool roundsBottomRight = lastRow && columnIndex + 1 == row.buttons.count;
            columnIndex++;
            NSString *text = button.text;
            if (hasReceipt && [button.action isKindOfClass:[TGBotReplyMarkupButtonActionPurchase class]]) {
                text = TGLocalized(@"Message.ReplyActionButtonShowReceipt");
            }
            
            bool hasStar = false;
            if ([button.action isKindOfClass:[TGBotReplyMarkupButtonActionPurchase class]]) {
                NSString *starText = TGReplyButtonStarTitle(text);
                if ([starText rangeOfString:TGReplyButtonStarSymbol].location != NSNotFound) {
                    hasStar = true;
                    text = starText;
                }
            }
            
            [_buttonTitles addObject:text ?: @""];
            NSString *displayTitle = [self displayTitleForText:text index:index];
            TGModernButtonViewModel *buttonModel = [self makeButton:displayTitle action:button.action roundsBottomLeft:roundsBottomLeft roundsBottomRight:roundsBottomRight];
            if (hasStar) {
                [_starButtonIndices addIndex:(NSUInteger)index];
                [self setStarTitle:displayTitle button:buttonModel maxWidth:CGFLOAT_MAX];
            }
            buttonModel.pressed = ^{
                __strong TGMessageReplyButtonsModel *strongSelf = weakSelf;
                if (strongSelf != nil) {
                    if (strongSelf.buttonActivated) {
                        strongSelf.buttonActivated(button, index);
                    }
                }
            };
            [self addSubmodel:buttonModel];
            [_buttons addObject:buttonModel];
        }
    }
    
    [self updateButtonIndexInProgress:false];
}

- (TGModernButtonViewModel *)makeButton:(NSString *)title action:(id)action roundsBottomLeft:(bool)roundsBottomLeft roundsBottomRight:(bool)roundsBottomRight {
    TGModernButtonViewModel *button = [[TGModernButtonViewModel alloc] init];
    button.presentation = _context.presentation;
    button.backgroundImage = [_context.presentation.images chatReplyButtonBackgroundImageRoundingBottomLeft:roundsBottomLeft bottomRight:roundsBottomRight highlighted:false];
    button.highlightedBackgroundImage = [_context.presentation.images chatReplyButtonBackgroundImageRoundingBottomLeft:roundsBottomLeft bottomRight:roundsBottomRight highlighted:true];
    button.title = title;
    button.titleColor = _context.presentation.pallete.chatReplyButtonIconColor;
    button.font = TGMediumSystemFontOfSize(16.0f);
    if ([action isKindOfClass:[TGBotReplyMarkupButtonActionUrl class]]) {
        button.supplementaryIcon = _context.presentation.images.chatReplyButtonUrlIcon;
    } else if ([action isKindOfClass:[TGBotReplyMarkupButtonActionWebApp class]]) {
        button.supplementaryIcon = _context.presentation.images.chatReplyButtonWebAppIcon;
    } else if ([action isKindOfClass:[TGBotReplyMarkupButtonActionCopyText class]]) {
        button.supplementaryIcon = _context.presentation.images.chatReplyButtonCopyIcon;
    } else if ([action isKindOfClass:[TGBotReplyMarkupButtonActionRequestPhone class]]) {
        button.supplementaryIcon = _context.presentation.images.chatReplyButtonPhoneIcon;
    } else if ([action isKindOfClass:[TGBotReplyMarkupButtonActionRequestLocation class]]) {
        button.supplementaryIcon = _context.presentation.images.chatReplyButtonLocationIcon;
    } else if ([action isKindOfClass:[TGBotReplyMarkupButtonActionSwitchInline class]]) {
        button.supplementaryIcon = _context.presentation.images.chatReplyButtonSwitchInlineIcon;
    } else if (action == nil) {
        button.supplementaryIcon = _context.presentation.images.chatReplyButtonActionIcon;
    }
    return button;
}

- (UIEdgeInsets)insets
{
    return UIEdgeInsetsMake(4.0f, 6.0f, 5.0f, 6.0f);
}

- (CGSize)buttonSize
{
    return CGSizeMake(151.0f, 42.0f);
}

- (CGFloat)rowSpacing
{
    return 4.0f;
}

- (CGFloat)columnSpacing
{
    return 4.0f;
}

- (CGFloat)minimumWidth {
    UIEdgeInsets insets = [self insets];
    CGFloat columnSpacing = [self columnSpacing];
    
    NSInteger buttonIndex = 0;
    CGFloat maxRowWidth = 0.0f;
    for (TGBotReplyMarkupRow *row in _replyMarkup.rows)
    {
        NSInteger columnCount = row.buttons.count;
        
        CGFloat rowWidth = 0.0f;
        NSInteger columnIndex = 0;
        for (__unused TGBotReplyMarkupButton *button in row.buttons)
        {
            TGModernButtonViewModel *buttonModel = _buttons[buttonIndex];
            CGFloat titleWidth = buttonModel.image != nil ? buttonModel.image.size.width : OGPlatformSingleLineTextSize(buttonModel.title, buttonModel.font).width;
            rowWidth += titleWidth + 38.0f;
            
            buttonIndex++;
            columnIndex++;
        }
        
        rowWidth += MAX(0, columnCount - 1) * columnSpacing;
        maxRowWidth = MAX(maxRowWidth, rowWidth);
    }
    
    return maxRowWidth + insets.left + insets.right;
}

- (void)layoutForContainerSize:(CGSize)containerSize
{
    int rowCount = (int)_replyMarkup.rows.count;
    
    CGSize contentSize = CGSizeZero;
    contentSize.width = containerSize.width;
    UIEdgeInsets insets = [self insets];
    CGSize buttonSize = [self buttonSize];
    
    CGFloat rowSpacing = [self rowSpacing];
    CGFloat columnSpacing = [self columnSpacing];
    
    contentSize.height = insets.top + insets.bottom + _replyMarkup.rows.count * buttonSize.height + MAX((int)_replyMarkup.rows.count - 1, 0) * rowSpacing;
    
    
    NSInteger buttonIndex = 0;
    NSInteger rowIndex = 0;
    for (TGBotReplyMarkupRow *row in _replyMarkup.rows)
    {
        NSInteger columnCount = row.buttons.count;
        buttonSize.width = CGFloor(((containerSize.width - insets.left - insets.right) + columnSpacing - columnCount * columnSpacing) / columnCount);
        
        CGFloat topEdge = insets.top + rowIndex * (buttonSize.height + rowSpacing);
        NSInteger columnIndex = 0;
        for (__unused TGBotReplyMarkupButton *button in row.buttons)
        {
            CGFloat leftEdge = insets.left + columnIndex * (buttonSize.width + columnSpacing);
            
            TGModernButtonViewModel *buttonModel = _buttons[buttonIndex];
            buttonModel.frame = CGRectMake(leftEdge, topEdge, buttonSize.width, buttonSize.height);
            if (buttonModel.image != nil && buttonModel.image.size.width > buttonSize.width - 8.0f)
                [self setStarTitle:buttonModel.accessibilityLabel button:buttonModel maxWidth:MAX(1.0f, buttonSize.width - 8.0f)];
            
            buttonIndex++;
            columnIndex++;
        }
        rowIndex++;
    }
    
    self.frame = CGRectMake(self.frame.origin.x, self.frame.origin.y, containerSize.width, [self buttonSize].height * rowCount + MAX(rowCount - 1, 0) * [self rowSpacing] + [self insets].top + [self insets].bottom);
}

- (void)bindSpecialViewsToContainer:(UIView *)container viewStorage:(TGModernViewStorage *)viewStorage atItemPosition:(CGPoint)itemPosition {
    [self bindViewToContainer:container viewStorage:viewStorage];
    self.boundView.frame = CGRectOffset(self.frame, itemPosition.x, itemPosition.y);
}

- (void)setButtonIndexInProgress:(NSUInteger)buttonIndexInProgress {
    if (_buttonIndexInProgress != buttonIndexInProgress) {
        _buttonIndexInProgress = buttonIndexInProgress;
        
        [self updateButtonIndexInProgress:true];
    }
}

- (void)updateButtonIndexInProgress:(bool)animated {
    NSUInteger index = 0;
    for (TGModernButtonViewModel *button in _buttons) {
        [button setDisplayProgress:index == _buttonIndexInProgress animated:animated];
        index++;
    }
}

@end
