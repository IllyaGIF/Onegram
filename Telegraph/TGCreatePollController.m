#import "TGCreatePollController.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGPresentation.h"
#import "TGPollMediaAttachment.h"
#import "TGPreparedPollMessage.h"
#import "TGPollOptionCollectionItem.h"
#import "TGPollMediaPicker.h"
#import "TGPollMediaSignals.h"
#import "TGCustomEmojiSignals.h"
#import "TGCollectionItemView.h"
#import "TGTelegraph.h"
#import "TGHeaderCollectionItem.h"
#import "TGCommentCollectionItem.h"
#import "TGButtonCollectionItem.h"
#import "TGSwitchCollectionItem.h"
#import "TGVariantCollectionItem.h"
#import "TGCustomAlertView.h"
#import "TGActionSheet.h"
#import "TGCustomActionSheet.h"
#import "TGLoginCountriesController.h"

static const NSUInteger TGCreatePollQuestionMaxLength = 255;
static const NSUInteger TGCreatePollOptionMaxLength = 100;
static const NSUInteger TGCreatePollSolutionMaxLength = 200;
static const NSUInteger TGCreatePollMaxOptions = 20;
static const NSUInteger TGCreatePollMinOptions = 2;
static const NSUInteger TGCreatePollMaxCountries = 12;
static const int32_t TGCreatePollDefaultDuration = 24 * 60 * 60;
static const int32_t TGCreatePollMinimumDeadlineInterval = 60;
static const int32_t TGCreatePollMaximumDeadlineInterval = 365 * 24 * 60 * 60;
static const CGFloat TGCreatePollDatePickerHeight = 216.0f;

@interface TGCreatePollDateItem : TGCollectionItem

@property (nonatomic, strong) NSDate *date;
@property (nonatomic, strong) NSDate *minimumDate;
@property (nonatomic, strong) NSDate *maximumDate;
@property (nonatomic, copy) void (^dateChanged)(NSDate *date);

@end

@interface TGCreatePollDateItemView : TGCollectionItemView
{
    UIDatePicker *_pickerView;
}

@property (nonatomic, copy) void (^dateChanged)(NSDate *date);

- (void)setDate:(NSDate *)date minimumDate:(NSDate *)minimumDate maximumDate:(NSDate *)maximumDate;

@end

@implementation TGCreatePollDateItemView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _pickerView = [[UIDatePicker alloc] initWithFrame:CGRectMake(0.0f, 0.0f, frame.size.width, TGCreatePollDatePickerHeight)];
        if (iosMajorVersion() >= 14 && [_pickerView respondsToSelector:NSSelectorFromString(@"setPreferredDatePickerStyle:")])
            [_pickerView setValue:@1 forKey:@"preferredDatePickerStyle"];
        _pickerView.datePickerMode = UIDatePickerModeDateAndTime;
        [_pickerView addTarget:self action:@selector(pickerValueChanged) forControlEvents:UIControlEventValueChanged];
        [self.contentView addSubview:_pickerView];
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    if (iosMajorVersion() >= 7 && presentation.pallete.collectionMenuTextColor != nil)
        [_pickerView setValue:presentation.pallete.collectionMenuTextColor forKey:@"textColor"];
}

- (void)setDate:(NSDate *)date minimumDate:(NSDate *)minimumDate maximumDate:(NSDate *)maximumDate
{
    _pickerView.minimumDate = minimumDate;
    _pickerView.maximumDate = maximumDate;
    if (date != nil)
        _pickerView.date = date;
}

- (void)pickerValueChanged
{
    if (_dateChanged)
        _dateChanged(_pickerView.date);
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    _pickerView.frame = self.contentView.bounds;
}

@end

@implementation TGCreatePollDateItem

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        self.selectable = false;
        self.highlightable = false;
    }
    return self;
}

- (Class)itemViewClass
{
    return [TGCreatePollDateItemView class];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize safeAreaInset:(UIEdgeInsets)__unused safeAreaInset
{
    return CGSizeMake(containerSize.width, TGCreatePollDatePickerHeight);
}

- (void)bindView:(TGCreatePollDateItemView *)view
{
    [super bindView:view];
    [view setDate:_date minimumDate:_minimumDate maximumDate:_maximumDate];
    __weak TGCreatePollDateItem *weakSelf = self;
    view.dateChanged = ^(NSDate *date)
    {
        __strong TGCreatePollDateItem *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_date = date;
        if (strongSelf->_dateChanged)
            strongSelf->_dateChanged(date);
    };
}

- (void)unbindView
{
    ((TGCreatePollDateItemView *)self.boundView).dateChanged = nil;
    [super unbindView];
}

@end

@interface TGCreatePollMediaState : NSObject

@property (nonatomic, strong) TGPollOptionCollectionItem *item;
@property (nonatomic, strong) TGPollAttachedMedia *media;
@property (nonatomic, strong) id<SDisposable> disposable;

@end

@implementation TGCreatePollMediaState

@end

@interface TGCreatePollController ()
{
    bool _allowPublicVoters;
    bool _broadcastChannel;
    bool _anonymous;
    bool _multipleChoice;
    bool _quiz;
    bool _openAnswers;
    bool _revoting;
    bool _shuffle;
    bool _limitDuration;
    bool _hideResults;
    bool _subscribersOnly;
    bool _customDeadline;
    bool _sendPending;
    int64_t _peerId;
    int64_t _accessHash;
    int32_t _duration;
    int32_t _closeDate;
    NSMutableArray *_mediaStates;
    TGProgressWindow *_progressWindow;
    NSMutableArray *_countries;
    NSMutableIndexSet *_correctIndices;
    NSMutableArray *_optionItems;

    TGPollOptionCollectionItem *_questionItem;
    TGButtonCollectionItem *_addOptionItem;
    TGCommentCollectionItem *_optionsFooterItem;
    TGSwitchCollectionItem *_anonymousItem;
    TGSwitchCollectionItem *_multipleChoiceItem;
    TGSwitchCollectionItem *_openAnswersItem;
    TGSwitchCollectionItem *_revotingItem;
    TGSwitchCollectionItem *_shuffleItem;
    TGSwitchCollectionItem *_quizItem;
    TGSwitchCollectionItem *_limitDurationItem;
    TGVariantCollectionItem *_durationItem;
    TGSwitchCollectionItem *_hideResultsItem;
    TGSwitchCollectionItem *_subscribersOnlyItem;
    TGVariantCollectionItem *_countriesItem;
    TGPollOptionCollectionItem *_solutionItem;
    TGCreatePollDateItem *_dateItem;

    TGCollectionMenuSection *_optionsSection;
    TGCollectionMenuSection *_settingsSection;
    TGCollectionMenuSection *_durationSection;
    TGCollectionMenuSection *_audienceSection;
    TGCollectionMenuSection *_solutionSection;
}

@end

@implementation TGCreatePollController

- (instancetype)initWithAllowPublicVoters:(bool)allowPublicVoters quiz:(bool)quiz
{
    return [self initWithAllowPublicVoters:allowPublicVoters quiz:quiz broadcastChannel:false];
}

- (TGSwitchCollectionItem *)switchItemWithTitle:(NSString *)title isOn:(bool)isOn changed:(void (^)(TGCreatePollController *controller, bool value))changed
{
    TGSwitchCollectionItem *item = [[TGSwitchCollectionItem alloc] initWithTitle:title isOn:isOn];
    __weak TGCreatePollController *weakSelf = self;
    item.toggled = ^(bool value, __unused TGSwitchCollectionItem *switchItem)
    {
        __strong TGCreatePollController *strongSelf = weakSelf;
        if (strongSelf != nil)
            changed(strongSelf, value);
    };
    return item;
}

- (instancetype)initWithAllowPublicVoters:(bool)allowPublicVoters quiz:(bool)quiz broadcastChannel:(bool)broadcastChannel
{
    return [self initWithAllowPublicVoters:allowPublicVoters quiz:quiz broadcastChannel:broadcastChannel peerId:0 accessHash:0];
}

- (instancetype)initWithAllowPublicVoters:(bool)allowPublicVoters quiz:(bool)quiz broadcastChannel:(bool)broadcastChannel peerId:(int64_t)peerId accessHash:(int64_t)accessHash
{
    self = [super init];
    if (self != nil)
    {
        _allowPublicVoters = allowPublicVoters;
        _broadcastChannel = broadcastChannel;
        _peerId = peerId != 0 ? peerId : TGTelegraphInstance.clientUserId;
        _accessHash = peerId != 0 ? accessHash : 0;
        _mediaStates = [[NSMutableArray alloc] init];
        _anonymous = true;
        _quiz = quiz;
        _revoting = true;
        _duration = TGCreatePollDefaultDuration;
        _countries = [[NSMutableArray alloc] init];
        _correctIndices = [[NSMutableIndexSet alloc] init];
        _optionItems = [[NSMutableArray alloc] init];

        [self setLeftBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Cancel") style:UIBarButtonItemStylePlain target:self action:@selector(cancelPressed)] animated:false];
        [self setRightBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"CreatePoll.Send") style:UIBarButtonItemStyleDone target:self action:@selector(sendPressed)] animated:false];

        __weak TGCreatePollController *weakSelf = self;
        void (^heightChanged)(void) = ^
        {
            __strong TGCreatePollController *strongSelf = weakSelf;
            if (strongSelf != nil)
            {
                [strongSelf.collectionLayout invalidateLayout];
                [strongSelf.collectionView layoutSubviews];
            }
        };

        _questionItem = [self createInputItemWithPlaceholder:TGLocalized(@"CreatePoll.QuestionPlaceholder") maxLength:TGCreatePollQuestionMaxLength];
        _questionItem.disallowNewLines = false;
        _questionItem.returnKeyType = UIReturnKeyDefault;
        _questionItem.textChanged = ^
        {
            __strong TGCreatePollController *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf updateNavigation];
        };
        _questionItem.heightChanged = heightChanged;
        TGCollectionMenuSection *questionSection = [[TGCollectionMenuSection alloc] initWithItems:@[[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"CreatePoll.Question")], _questionItem]];
        questionSection.insets = UIEdgeInsetsMake(24.0f, 0.0f, 16.0f, 0.0f);
        [self.menuSections addSection:questionSection];

        _addOptionItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"CreatePoll.AddOption") action:@selector(addOptionPressed)];
        _addOptionItem.deselectAutomatically = true;
        _optionsFooterItem = [[TGCommentCollectionItem alloc] initWithText:@""];
        _optionsSection = [[TGCollectionMenuSection alloc] initWithItems:@[]];
        [self.menuSections addSection:_optionsSection];

        for (NSUInteger index = 0; index < TGCreatePollMinOptions; index++)
            [_optionItems addObject:[self createOptionItem]];

        _anonymousItem = [self switchItemWithTitle:TGLocalized(@"CreatePoll.Anonymous") isOn:_anonymous changed:^(TGCreatePollController *controller, bool value)
        {
            controller->_anonymous = value;
            if (value && controller->_openAnswers)
            {
                controller->_openAnswers = false;
                [controller->_openAnswersItem setIsOn:false animated:true];
            }
        }];
        _multipleChoiceItem = [self switchItemWithTitle:TGLocalized(@"CreatePoll.MultipleChoice") isOn:_multipleChoice changed:^(TGCreatePollController *controller, bool value)
        {
            controller->_multipleChoice = value;
            if (!value && controller->_correctIndices.count > 1)
            {
                NSUInteger firstIndex = [controller->_correctIndices firstIndex];
                [controller->_correctIndices removeAllIndexes];
                [controller->_correctIndices addIndex:firstIndex];
            }
            [controller rebuildOptionsSection:true];
        }];
        _openAnswersItem = [self switchItemWithTitle:TGLocalized(@"CreatePoll.OpenAnswers") isOn:_openAnswers changed:^(TGCreatePollController *controller, bool value)
        {
            controller->_openAnswers = value;
            if (value && controller->_anonymous && controller->_allowPublicVoters)
            {
                controller->_anonymous = false;
                [controller->_anonymousItem setIsOn:false animated:true];
            }
        }];
        _revotingItem = [self switchItemWithTitle:TGLocalized(@"CreatePoll.Revoting") isOn:_revoting changed:^(TGCreatePollController *controller, bool value)
        {
            controller->_revoting = value;
        }];
        _shuffleItem = [self switchItemWithTitle:TGLocalized(@"CreatePoll.ShuffleOptions") isOn:_shuffle changed:^(TGCreatePollController *controller, bool value)
        {
            controller->_shuffle = value;
        }];
        _quizItem = [self switchItemWithTitle:TGLocalized(@"CreatePoll.Quiz") isOn:_quiz changed:^(TGCreatePollController *controller, bool value)
        {
            [controller setQuiz:value];
        }];
        _settingsSection = [[TGCollectionMenuSection alloc] initWithItems:@[]];
        [self.menuSections addSection:_settingsSection];

        _limitDurationItem = [self switchItemWithTitle:TGLocalized(@"CreatePoll.LimitDuration") isOn:_limitDuration changed:^(TGCreatePollController *controller, bool value)
        {
            controller->_limitDuration = value;
            [controller rebuildDurationSection:true];
        }];
        _durationItem = [[TGVariantCollectionItem alloc] initWithTitle:TGLocalized(@"CreatePoll.Duration") variant:@"" action:@selector(durationPressed)];
        _durationItem.deselectAutomatically = true;
        _hideResultsItem = [self switchItemWithTitle:TGLocalized(@"CreatePoll.HideResults") isOn:_hideResults changed:^(TGCreatePollController *controller, bool value)
        {
            controller->_hideResults = value;
        }];
        _durationSection = [[TGCollectionMenuSection alloc] initWithItems:@[]];
        [self.menuSections addSection:_durationSection];

        _subscribersOnlyItem = [self switchItemWithTitle:TGLocalized(@"CreatePoll.SubscribersOnly") isOn:_subscribersOnly changed:^(TGCreatePollController *controller, bool value)
        {
            controller->_subscribersOnly = value;
        }];
        _countriesItem = [[TGVariantCollectionItem alloc] initWithTitle:TGLocalized(@"CreatePoll.Countries") variant:@"" action:@selector(countriesPressed)];
        _countriesItem.deselectAutomatically = true;
        _audienceSection = [[TGCollectionMenuSection alloc] initWithItems:@[]];
        [self.menuSections addSection:_audienceSection];

        _solutionItem = [self createInputItemWithPlaceholder:TGLocalized(@"CreatePoll.SolutionPlaceholder") maxLength:TGCreatePollSolutionMaxLength];
        _solutionItem.disallowNewLines = false;
        _solutionItem.returnKeyType = UIReturnKeyDefault;
        _solutionItem.allowsFormatting = true;
        _solutionItem.heightChanged = heightChanged;

        _dateItem = [[TGCreatePollDateItem alloc] init];
        _dateItem.dateChanged = ^(NSDate *date)
        {
            __strong TGCreatePollController *strongSelf = weakSelf;
            if (strongSelf == nil)
                return;
            strongSelf->_closeDate = (int32_t)[date timeIntervalSince1970];
            [strongSelf updateDurationVariant];
        };
        _solutionSection = [[TGCollectionMenuSection alloc] initWithItems:@[[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"CreatePoll.Solution")], _solutionItem, [[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"CreatePoll.SolutionInfo")]]];

        [self updateTitle];
        [self rebuildOptionsSection:false];
        [self rebuildSettingsSection:false];
        [self rebuildDurationSection:false];
        [self rebuildAudienceSection:false];
        [self updateSolutionSection];
        [self updateNavigation];
    }
    return self;
}

- (void)dealloc
{
    for (TGCreatePollMediaState *state in _mediaStates)
        [state.disposable dispose];
    [_progressWindow dismiss:false];
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    if ([_questionItem text].length == 0)
        [_questionItem becomeFirstResponder];
}

- (TGPollOptionCollectionItem *)createInputItemWithPlaceholder:(NSString *)placeholder maxLength:(NSUInteger)maxLength
{
    TGPollOptionCollectionItem *item = [[TGPollOptionCollectionItem alloc] init];
    item.placeholder = placeholder;
    item.maxLength = maxLength;
    item.allowsMedia = true;
    item.allowsCustomEmoji = iosMajorVersion() >= 6 && [TGCustomEmojiSignals canSendCustomEmoji];
    __weak TGCreatePollController *weakSelf = self;
    __weak TGPollOptionCollectionItem *weakItem = item;
    item.attachPressed = ^
    {
        __strong TGCreatePollController *strongSelf = weakSelf;
        __strong TGPollOptionCollectionItem *strongItem = weakItem;
        if (strongSelf != nil && strongItem != nil)
            [strongSelf attachPressedForItem:strongItem];
    };
    item.emojiPressed = ^
    {
        __strong TGCreatePollController *strongSelf = weakSelf;
        __strong TGPollOptionCollectionItem *strongItem = weakItem;
        if (strongSelf != nil && strongItem != nil)
            [strongSelf emojiPressedForItem:strongItem];
    };
    return item;
}

- (TGCreatePollMediaState *)mediaStateForItem:(TGPollOptionCollectionItem *)item
{
    for (TGCreatePollMediaState *state in _mediaStates)
    {
        if (state.item == item)
            return state;
    }
    return nil;
}

- (void)removeMediaForItem:(TGPollOptionCollectionItem *)item
{
    TGCreatePollMediaState *state = [self mediaStateForItem:item];
    if (state != nil)
    {
        [state.disposable dispose];
        [_mediaStates removeObject:state];
    }
    [item clearMedia];
}

- (bool)hasPendingUploads
{
    for (TGCreatePollMediaState *state in _mediaStates)
    {
        if (state.media == nil)
            return true;
    }
    return false;
}

- (void)emojiPressedForItem:(TGPollOptionCollectionItem *)item
{
    __weak TGPollOptionCollectionItem *weakItem = item;
    [TGPollMediaPicker presentEmojiPickerFromController:self selected:^(TGCustomEmojiItem *emoji, UIImage *image)
    {
        __strong TGPollOptionCollectionItem *strongItem = weakItem;
        if (emoji.alt.length != 0)
            [strongItem insertCustomEmojiWithDocumentId:emoji.documentId alt:emoji.alt image:image];
    }];
}

- (void)attachPressedForItem:(TGPollOptionCollectionItem *)item
{
    [self.view endEditing:true];
    __weak TGCreatePollController *weakSelf = self;
    __weak TGPollOptionCollectionItem *weakItem = item;
    [TGPollMediaPicker presentFromController:self peerId:_peerId accessHash:_accessHash allowRemove:item.hasMedia selected:^(SSignal *mediaSignal, UIImage *previewImage, NSString *fileName)
    {
        __strong TGCreatePollController *strongSelf = weakSelf;
        __strong TGPollOptionCollectionItem *strongItem = weakItem;
        if (strongSelf != nil && strongItem != nil)
            [strongSelf setMediaSignal:mediaSignal previewImage:previewImage fileName:fileName forItem:strongItem];
    } removed:^
    {
        __strong TGCreatePollController *strongSelf = weakSelf;
        __strong TGPollOptionCollectionItem *strongItem = weakItem;
        if (strongSelf != nil && strongItem != nil)
            [strongSelf removeMediaForItem:strongItem];
    }];
}

- (void)setMediaSignal:(SSignal *)mediaSignal previewImage:(UIImage *)previewImage fileName:(NSString *)fileName forItem:(TGPollOptionCollectionItem *)item
{
    [self removeMediaForItem:item];

    TGCreatePollMediaState *state = [[TGCreatePollMediaState alloc] init];
    state.item = item;
    [_mediaStates addObject:state];
    [item setMediaPreviewImage:previewImage fileName:fileName uploading:true progress:0.0f];

    __weak TGCreatePollController *weakSelf = self;
    __weak TGCreatePollMediaState *weakState = state;
    SMetaDisposable *disposable = [[SMetaDisposable alloc] init];
    state.disposable = disposable;
    [disposable setDisposable:[[mediaSignal deliverOn:[SQueue mainQueue]] startWithNext:^(id next)
    {
        __strong TGCreatePollController *strongSelf = weakSelf;
        __strong TGCreatePollMediaState *strongState = weakState;
        if (strongSelf == nil || strongState == nil || ![strongSelf->_mediaStates containsObject:strongState])
            return;
        if ([next isKindOfClass:[NSNumber class]])
            [strongState.item setMediaPreviewImage:nil fileName:nil uploading:true progress:[next floatValue]];
        else if ([next isKindOfClass:[TGPollAttachedMedia class]])
        {
            strongState.media = next;
            [strongState.item setMediaAttachment:((TGPollAttachedMedia *)next).attachment previewImage:((TGPollAttachedMedia *)next).previewImage];
            [strongSelf continuePendingSend];
        }
    } error:^(__unused id error)
    {
        __strong TGCreatePollController *strongSelf = weakSelf;
        __strong TGCreatePollMediaState *strongState = weakState;
        if (strongSelf == nil || strongState == nil || ![strongSelf->_mediaStates containsObject:strongState])
            return;
        [strongSelf mediaUploadFailedForState:strongState];
    } completed:^
    {
        __strong TGCreatePollController *strongSelf = weakSelf;
        __strong TGCreatePollMediaState *strongState = weakState;
        if (strongSelf != nil && strongState != nil && strongState.media == nil && [strongSelf->_mediaStates containsObject:strongState])
            [strongSelf mediaUploadFailedForState:strongState];
    }]];
}

- (void)mediaUploadFailedForState:(TGCreatePollMediaState *)state
{
    [self removeMediaForItem:state.item];
    [self cancelPendingSend];
    [self presentError:TGLocalized(@"CreatePoll.MediaUploadFailed")];
}

- (void)cancelPendingSend
{
    if (!_sendPending)
        return;
    _sendPending = false;
    [_progressWindow dismiss:true];
    _progressWindow = nil;
}

- (void)continuePendingSend
{
    if (!_sendPending || [self hasPendingUploads])
        return;
    [self cancelPendingSend];
    [self sendPressed];
}

- (void)updateTitle
{
    self.title = _quiz ? TGLocalized(@"CreatePoll.QuizTitle") : TGLocalized(@"CreatePoll.Title");
}

- (void)reloadCollection
{
    [self.collectionLayout invalidateLayout];
    [self.collectionView reloadData];
}

- (TGPollOptionCollectionItem *)createOptionItem
{
    TGPollOptionCollectionItem *item = [self createInputItemWithPlaceholder:TGLocalized(@"CreatePoll.OptionPlaceholder") maxLength:TGCreatePollOptionMaxLength];
    item.quiz = _quiz;
    __weak TGCreatePollController *weakSelf = self;
    __weak TGPollOptionCollectionItem *weakItem = item;
    item.textChanged = ^
    {
        __strong TGCreatePollController *strongSelf = weakSelf;
        if (strongSelf != nil)
            [strongSelf updateNavigation];
    };
    item.heightChanged = ^
    {
        __strong TGCreatePollController *strongSelf = weakSelf;
        if (strongSelf != nil)
        {
            [strongSelf.collectionLayout invalidateLayout];
            [strongSelf.collectionView layoutSubviews];
        }
    };
    item.returned = ^
    {
        __strong TGCreatePollController *strongSelf = weakSelf;
        __strong TGPollOptionCollectionItem *strongItem = weakItem;
        if (strongSelf != nil && strongItem != nil)
            [strongSelf optionReturned:strongItem];
    };
    item.deletePressed = ^
    {
        __strong TGCreatePollController *strongSelf = weakSelf;
        __strong TGPollOptionCollectionItem *strongItem = weakItem;
        if (strongSelf != nil && strongItem != nil)
            [strongSelf deleteOption:strongItem];
    };
    item.correctPressed = ^
    {
        __strong TGCreatePollController *strongSelf = weakSelf;
        __strong TGPollOptionCollectionItem *strongItem = weakItem;
        if (strongSelf != nil && strongItem != nil)
            [strongSelf selectCorrectOption:strongItem];
    };
    return item;
}

- (void)rebuildOptionsSection:(bool)reload
{
    bool canDelete = _optionItems.count > TGCreatePollMinOptions;
    [_optionItems enumerateObjectsUsingBlock:^(TGPollOptionCollectionItem *item, NSUInteger index, __unused BOOL *stop)
    {
        item.quiz = _quiz;
        item.correct = _quiz && [_correctIndices containsIndex:index];
        item.canDelete = canDelete;
        item.returnKeyType = index + 1 < _optionItems.count || _optionItems.count < TGCreatePollMaxOptions ? UIReturnKeyNext : UIReturnKeyDone;
    }];

    NSMutableArray *items = [[NSMutableArray alloc] init];
    [items addObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"CreatePoll.Options")]];
    [items addObjectsFromArray:_optionItems];
    NSUInteger remaining = TGCreatePollMaxOptions - MIN(TGCreatePollMaxOptions, _optionItems.count);
    if (remaining != 0)
        [items addObject:_addOptionItem];
    if (remaining == 0)
        _optionsFooterItem.text = TGLocalized(@"CreatePoll.OptionsLimitReached");
    else
        _optionsFooterItem.text = [effectiveLocalization() getPluralized:@"CreatePoll.OptionsRemaining" count:(int32_t)remaining];
    if (_quiz)
        _optionsFooterItem.text = [NSString stringWithFormat:@"%@ %@", TGLocalized(_multipleChoice ? @"CreatePoll.SelectCorrectMultiple" : @"CreatePoll.SelectCorrect"), _optionsFooterItem.text];
    [items addObject:_optionsFooterItem];
    [_optionsSection replaceItems:items];

    if (reload)
        [self reloadCollection];
}

- (void)rebuildSettingsSection:(bool)reload
{
    NSMutableArray *items = [[NSMutableArray alloc] init];
    [items addObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"CreatePoll.Settings")]];
    if (_allowPublicVoters)
        [items addObject:_anonymousItem];
    [items addObject:_multipleChoiceItem];
    if (!_quiz)
    {
        if (_allowPublicVoters)
            [items addObject:_openAnswersItem];
        [items addObject:_revotingItem];
    }
    [items addObject:_shuffleItem];
    [items addObject:_quizItem];
    [items addObject:[[TGCommentCollectionItem alloc] initWithText:TGLocalized(_quiz ? @"CreatePoll.QuizInfo" : @"CreatePoll.SettingsInfo")]];
    [_settingsSection replaceItems:items];
    if (reload)
        [self reloadCollection];
}

- (void)updateDurationVariant
{
    _durationItem.variant = _customDeadline ? [TGDateUtils stringForPreciseDate:_closeDate] : [TGStringUtils stringForMessageTimerSeconds:(NSUInteger)_duration];
}

- (void)rebuildDurationSection:(bool)reload
{
    [self updateDurationVariant];
    NSMutableArray *items = [[NSMutableArray alloc] init];
    [items addObject:_limitDurationItem];
    if (_limitDuration)
    {
        [items addObject:_durationItem];
        if (_customDeadline)
        {
            NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
            _dateItem.minimumDate = [NSDate dateWithTimeIntervalSince1970:now + TGCreatePollMinimumDeadlineInterval];
            _dateItem.maximumDate = [NSDate dateWithTimeIntervalSince1970:now + TGCreatePollMaximumDeadlineInterval];
            _dateItem.date = [NSDate dateWithTimeIntervalSince1970:_closeDate];
            [items addObject:_dateItem];
        }
        if (!_quiz)
            [items addObject:_hideResultsItem];
    }
    [items addObject:[[TGCommentCollectionItem alloc] initWithText:TGLocalized(_quiz ? @"CreatePoll.LimitDurationQuizInfo" : @"CreatePoll.LimitDurationInfo")]];
    [_durationSection replaceItems:items];
    if (reload)
        [self reloadCollection];
}

- (void)rebuildAudienceSection:(bool)reload
{
    NSMutableArray *names = [[NSMutableArray alloc] initWithCapacity:_countries.count];
    for (NSString *countryId in _countries)
        [names addObject:[TGLoginCountriesController localizedCountryNameByCountryId:countryId] ?: [countryId uppercaseString]];
    _countriesItem.variant = names.count == 0 ? TGLocalized(@"CreatePoll.CountriesAll") : [names componentsJoinedByString:@", "];

    NSMutableArray *items = [[NSMutableArray alloc] init];
    if (_broadcastChannel)
        [items addObject:_subscribersOnlyItem];
    [items addObject:_countriesItem];
    [items addObject:[[TGCommentCollectionItem alloc] initWithText:TGLocalized(_broadcastChannel ? @"CreatePoll.AudienceChannelInfo" : @"CreatePoll.AudienceInfo")]];
    [_audienceSection replaceItems:items];
    if (reload)
        [self reloadCollection];
}

- (void)updateSolutionSection
{
    NSUInteger index = [self indexForSection:_solutionSection];
    if (_quiz && index == NSNotFound)
        [self.menuSections insertSection:_solutionSection atIndex:[self indexForSection:_settingsSection] + 1];
    else if (!_quiz && index != NSNotFound)
        [self.menuSections deleteSectionByReference:_solutionSection];
}

- (void)setQuiz:(bool)quiz
{
    if (_quiz == quiz)
        return;
    [self.view endEditing:true];
    _quiz = quiz;
    if (_quizItem.isOn != quiz)
        [_quizItem setIsOn:quiz animated:true];
    if (!quiz)
        [_correctIndices removeAllIndexes];
    [self updateTitle];
    [self updateSolutionSection];
    [self rebuildSettingsSection:false];
    [self rebuildDurationSection:false];
    [self rebuildOptionsSection:true];
    [self updateNavigation];
}

- (void)durationPressed
{
    [self.view endEditing:true];
    NSArray *durations = @[@(60 * 60), @(3 * 60 * 60), @(8 * 60 * 60), @(24 * 60 * 60), @(72 * 60 * 60)];
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    for (NSNumber *duration in durations)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:[TGStringUtils stringForMessageTimerSeconds:[duration unsignedIntegerValue]] action:[duration stringValue]]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"CreatePoll.DurationCustom") action:@"custom"]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
    [[[TGCustomActionSheet alloc] initWithTitle:nil actions:actions actionBlock:^(TGCreatePollController *controller, NSString *action)
    {
        if ([action isEqualToString:@"custom"])
        {
            if (!controller->_customDeadline)
            {
                controller->_customDeadline = true;
                controller->_closeDate = (int32_t)[[NSDate date] timeIntervalSince1970] + controller->_duration;
            }
            [controller rebuildDurationSection:true];
            return;
        }
        int32_t duration = [action intValue];
        if (duration <= 0)
            return;
        controller->_customDeadline = false;
        controller->_duration = duration;
        [controller rebuildDurationSection:true];
    } target:self] showInView:self.view];
}

- (void)countriesPressed
{
    [self.view endEditing:true];
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    if (_countries.count < TGCreatePollMaxCountries)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"CreatePoll.CountriesAdd") action:@"add"]];
    if (_countries.count != 0)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"CreatePoll.CountriesClear") action:@"clear" type:TGActionSheetActionTypeDestructive]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
    [[[TGCustomActionSheet alloc] initWithTitle:nil actions:actions actionBlock:^(TGCreatePollController *controller, NSString *action)
    {
        if ([action isEqualToString:@"add"])
            [controller presentCountryPicker];
        else if ([action isEqualToString:@"clear"])
        {
            [controller->_countries removeAllObjects];
            [controller rebuildAudienceSection:true];
        }
    } target:self] showInView:self.view];
}

- (void)presentCountryPicker
{
    TGLoginCountriesController *countriesController = [[TGLoginCountriesController alloc] initWithCodes:false];
    countriesController.presentation = self.presentation;
    __weak TGCreatePollController *weakSelf = self;
    countriesController.countrySelected = ^(__unused int code, __unused NSString *name, NSString *countryId)
    {
        __strong TGCreatePollController *strongSelf = weakSelf;
        NSString *normalized = [countryId uppercaseString];
        if (strongSelf == nil || normalized.length != 2 || [strongSelf->_countries containsObject:normalized])
            return;
        [strongSelf->_countries addObject:normalized];
        [strongSelf rebuildAudienceSection:true];
    };
    TGNavigationController *navigationController = [TGNavigationController navigationControllerWithRootController:countriesController];
    [self presentViewController:navigationController animated:true completion:nil];
}

- (void)addOptionPressed
{
    if (_optionItems.count >= TGCreatePollMaxOptions)
        return;
    TGPollOptionCollectionItem *item = [self createOptionItem];
    [_optionItems addObject:item];
    [self rebuildOptionsSection:true];
    [self updateNavigation];
    [self focusItem:item];
}

- (void)focusItem:(TGPollOptionCollectionItem *)item
{
    __weak TGPollOptionCollectionItem *weakItem = item;
    dispatch_async(dispatch_get_main_queue(), ^
    {
        __strong TGPollOptionCollectionItem *strongItem = weakItem;
        [strongItem becomeFirstResponder];
    });
}

- (void)optionReturned:(TGPollOptionCollectionItem *)item
{
    NSUInteger index = [_optionItems indexOfObject:item];
    if (index == NSNotFound)
        return;
    if (index + 1 < _optionItems.count)
        [self focusItem:_optionItems[index + 1]];
    else if (_optionItems.count < TGCreatePollMaxOptions)
        [self addOptionPressed];
    else
        [self.view endEditing:true];
}

- (void)deleteOption:(TGPollOptionCollectionItem *)item
{
    NSUInteger index = [_optionItems indexOfObject:item];
    if (index == NSNotFound || _optionItems.count <= TGCreatePollMinOptions)
        return;
    [self.view endEditing:true];
    [self removeMediaForItem:item];
    [_optionItems removeObjectAtIndex:index];
    NSMutableIndexSet *shifted = [[NSMutableIndexSet alloc] init];
    for (NSUInteger correctIndex = [_correctIndices firstIndex]; correctIndex != NSNotFound; correctIndex = [_correctIndices indexGreaterThanIndex:correctIndex])
    {
        if (correctIndex < index)
            [shifted addIndex:correctIndex];
        else if (correctIndex > index)
            [shifted addIndex:correctIndex - 1];
    }
    _correctIndices = shifted;
    [self rebuildOptionsSection:true];
    [self updateNavigation];
}

- (void)selectCorrectOption:(TGPollOptionCollectionItem *)item
{
    NSUInteger index = [_optionItems indexOfObject:item];
    if (index == NSNotFound || !_quiz)
        return;
    if (_multipleChoice)
    {
        if ([_correctIndices containsIndex:index])
            [_correctIndices removeIndex:index];
        else
            [_correctIndices addIndex:index];
    }
    else
    {
        [_correctIndices removeAllIndexes];
        [_correctIndices addIndex:index];
    }
    [_optionItems enumerateObjectsUsingBlock:^(TGPollOptionCollectionItem *option, NSUInteger optionIndex, __unused BOOL *stop)
    {
        option.correct = [_correctIndices containsIndex:optionIndex];
    }];
    [self updateNavigation];
}

- (NSArray *)filledOptionIndices
{
    NSMutableArray *indices = [[NSMutableArray alloc] init];
    [_optionItems enumerateObjectsUsingBlock:^(TGPollOptionCollectionItem *item, NSUInteger index, __unused BOOL *stop)
    {
        if ([item trimmedTextWithEntities:NULL].length != 0)
            [indices addObject:@(index)];
    }];
    return indices;
}

- (bool)isDirty
{
    return [_questionItem trimmedTextWithEntities:NULL].length != 0 || [self filledOptionIndices].count != 0 || [_solutionItem trimmedTextWithEntities:NULL].length != 0 || _mediaStates.count != 0;
}

- (void)updateNavigation
{
    self.navigationItem.rightBarButtonItem.enabled = [_questionItem trimmedTextWithEntities:NULL].length != 0 && [self filledOptionIndices].count >= TGCreatePollMinOptions;
}

- (void)cancelPressed
{
    [self.view endEditing:true];
    [self cancelPendingSend];
    if (![self isDirty])
    {
        [self dismiss];
        return;
    }
    __weak TGCreatePollController *weakSelf = self;
    [TGCustomAlertView presentAlertWithTitle:nil message:TGLocalized(@"CreatePoll.DiscardMessage") cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"CreatePoll.Discard") destructive:true completionBlock:^(bool okButtonPressed)
    {
        __strong TGCreatePollController *strongSelf = weakSelf;
        if (okButtonPressed && strongSelf != nil)
            [strongSelf dismiss];
    } disableKeyboardWorkaround:false];
}

- (void)dismiss
{
    TGDismissViewController(self, true, nil);
}

- (void)presentError:(NSString *)message
{
    [TGCustomAlertView presentAlertWithTitle:nil message:message cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
}

- (void)sendPressed
{
    [self.view endEditing:true];
    NSArray *questionEntities = nil;
    NSString *question = [_questionItem trimmedTextWithEntities:&questionEntities];
    NSArray *filledIndices = [self filledOptionIndices];
    if (question.length == 0 || filledIndices.count < TGCreatePollMinOptions)
        return;

    NSMutableArray *answers = [[NSMutableArray alloc] init];
    NSMutableArray *answerEntities = [[NSMutableArray alloc] init];
    NSMutableArray *answerMedia = [[NSMutableArray alloc] init];
    NSMutableSet *uniqueAnswers = [[NSMutableSet alloc] init];
    NSMutableArray *correctIndices = [[NSMutableArray alloc] init];
    for (NSNumber *index in filledIndices)
    {
        TGPollOptionCollectionItem *optionItem = _optionItems[index.unsignedIntegerValue];
        NSArray *entities = nil;
        NSString *text = [optionItem trimmedTextWithEntities:&entities];
        if ([uniqueAnswers containsObject:[text lowercaseString]])
        {
            [self presentError:TGLocalized(@"CreatePoll.ErrorDuplicate")];
            return;
        }
        [uniqueAnswers addObject:[text lowercaseString]];
        if ([_correctIndices containsIndex:index.unsignedIntegerValue])
            [correctIndices addObject:@((int32_t)answers.count)];
        [answers addObject:text];
        [answerEntities addObject:entities ?: @[]];
        [answerMedia addObject:[self mediaStateForItem:optionItem] ?: [NSNull null]];
    }

    NSArray *solutionEntities = nil;
    NSString *solution = _quiz ? [_solutionItem trimmedTextWithEntities:&solutionEntities] : nil;
    TGCreatePollMediaState *solutionMediaState = _quiz ? [self mediaStateForItem:_solutionItem] : nil;
    if (solutionMediaState != nil && solution.length == 0)
    {
        [self presentError:TGLocalized(@"CreatePoll.ErrorSolutionMedia")];
        return;
    }

    int32_t closeDate = _limitDuration && _customDeadline ? _closeDate : 0;
    if (closeDate != 0 && closeDate < (int32_t)[[NSDate date] timeIntervalSince1970] + TGCreatePollMinimumDeadlineInterval)
    {
        [self presentError:TGLocalized(@"CreatePoll.ErrorDeadline")];
        return;
    }

    if (_quiz && correctIndices.count == 0)
    {
        [self presentError:TGLocalized(@"CreatePoll.ErrorSelectCorrect")];
        return;
    }
    if (_quiz && !_multipleChoice && correctIndices.count > 1)
        [correctIndices removeObjectsInRange:NSMakeRange(1, correctIndices.count - 1)];

    bool publicVoters = _allowPublicVoters && !_anonymous;
    int32_t flags = 0;
    if (publicVoters)
        flags |= TGPollFlagPublicVoters;
    if (_multipleChoice)
        flags |= TGPollFlagMultipleChoice;
    if (_quiz)
        flags |= TGPollFlagQuiz;
    if (!_quiz && _openAnswers && publicVoters)
        flags |= TGPollFlagOpenAnswers;
    if (!_quiz && !_revoting)
        flags |= TGPollFlagRevotingDisabled;
    if (_shuffle)
        flags |= TGPollFlagShuffleAnswers;
    if (!_quiz && _limitDuration && _hideResults)
        flags |= TGPollFlagHideResultsUntilClose;
    if (_broadcastChannel && _subscribersOnly)
        flags |= TGPollFlagSubscribersOnly;

    if ([self hasPendingUploads])
    {
        if (!_sendPending)
        {
            _sendPending = true;
            _progressWindow = [[TGProgressWindow alloc] init];
            [_progressWindow show:true];
        }
        return;
    }

    NSMutableArray *answerAttachedMedia = [[NSMutableArray alloc] initWithCapacity:answerMedia.count];
    for (TGCreatePollMediaState *state in answerMedia)
    {
        TGPollAttachedMedia *media = [state isKindOfClass:[TGCreatePollMediaState class]] ? state.media : nil;
        [answerAttachedMedia addObject:media ?: [NSNull null]];
    }

    TGPreparedPollMessage *pollMessage = [[TGPreparedPollMessage alloc] initWithQuestion:question questionEntities:questionEntities answers:answers answerEntities:answerEntities flags:flags correctAnswerIndices:_quiz ? correctIndices : nil solution:solution solutionEntities:solutionEntities closePeriod:_limitDuration && !_customDeadline ? _duration : 0 closeDate:closeDate countries:_countries replyMessage:nil replyMarkup:nil];
    [pollMessage setAttachedMedia:[self mediaStateForItem:_questionItem].media answerMedia:answerAttachedMedia solutionMedia:solutionMediaState.media];
    void (^completion)(TGPreparedPollMessage *) = _completion;
    [self dismiss];
    if (completion)
        completion(pollMessage);
}

@end
