/*
 * This is the source code of Telegram for iOS v. 1.1
 * It is licensed under GNU GPL v. 2 or later.
 * You should have received a copy of the license in this archive (see LICENSE).
 *
 * Copyright Peter Iakovlev, 2013.
 */

#import "TGAlertSoundController.h"

#import <MobileCoreServices/MobileCoreServices.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "../OnegramPlatform/OGPlatformVersion.h"

#import "TGHeaderCollectionItem.h"
#import "TGCheckCollectionItem.h"
#import "TGCloudToneCollectionItem.h"
#import "TGRingtoneChatFilesController.h"
#import "TGButtonCollectionItem.h"
#import "TGCommentCollectionItem.h"

#import "TGAppDelegate.h"
#import "TGCustomAlertView.h"
#import "TGPresentation.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGProgressWindow.h"
#import "TGRingtoneStore.h"

@interface TGAlertSoundController () <UIDocumentPickerDelegate>
{
    NSArray *_soundInfoList;
    NSArray *_ringtones;
    NSNumber *_defaultSoundId;
    
    TGCollectionMenuSection *_cloudSection;
    TGCollectionMenuSection *_modernSection;
    TGCollectionMenuSection *_classicSection;
    
    SMetaDisposable *_ringtonesDisposable;
    SMetaDisposable *_playbackDisposable;
    SMetaDisposable *_updateDisposable;
    bool _hasExplicitSelection;
}

@end

@implementation TGAlertSoundController

- (id)initWithTitle:(NSString *)title soundInfoList:(NSArray *)soundInfoList defaultId:(NSNumber *)defaultId
{
    self = [super init];
    if (self != nil)
    {
        [self setTitleText:title];
        [self setLeftBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Cancel") style:UIBarButtonItemStylePlain target:self action:@selector(cancelPressed)]];
        [self setRightBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Done") style:UIBarButtonItemStyleDone target:self action:@selector(donePressed)]];
        
        _defaultSoundId = defaultId;
        _soundInfoList = soundInfoList;
        _ringtones = [TGRingtoneStore cachedRingtones];
        _ringtonesDisposable = [[SMetaDisposable alloc] init];
        _playbackDisposable = [[SMetaDisposable alloc] init];
        _updateDisposable = [[SMetaDisposable alloc] init];
        
        for (NSDictionary *soundInfo in soundInfoList)
        {
            if ([soundInfo[@"selected"] boolValue])
            {
                _currentSoundId = soundInfo[@"soundId"];
                _hasExplicitSelection = true;
            }
        }
        
        _cloudSection = [[TGCollectionMenuSection alloc] initWithItems:@[]];
        UIEdgeInsets topSectionInsets = _cloudSection.insets;
        topSectionInsets.top = 32.0f;
        _cloudSection.insets = topSectionInsets;
        _modernSection = [[TGCollectionMenuSection alloc] initWithItems:@[]];
        _classicSection = [[TGCollectionMenuSection alloc] initWithItems:@[]];
        [self.menuSections addSection:_cloudSection];
        [self.menuSections addSection:_modernSection];
        [self.menuSections addSection:_classicSection];
        [self rebuildSections];
        
        __weak TGAlertSoundController *weakSelf = self;
        [_ringtonesDisposable setDisposable:[[[TGRingtoneStore savedRingtones] deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *ringtones)
        {
            __strong TGAlertSoundController *strongSelf = weakSelf;
            [strongSelf applyRingtones:ringtones];
        }]];
    }
    return self;
}

- (void)dealloc
{
    [_ringtonesDisposable dispose];
    [_playbackDisposable dispose];
    [_updateDisposable dispose];
}

- (void)setCurrentSoundId:(NSNumber *)currentSoundId
{
    _currentSoundId = currentSoundId;
    _hasExplicitSelection = currentSoundId != nil;
    [self rebuildSections];
}

- (void)applyRingtones:(NSArray *)ringtones
{
    _ringtones = ringtones;
    [self rebuildSections];
    [self.collectionView reloadData];
}

- (void)rebuildSections
{
    NSMutableArray *cloudItems = [[NSMutableArray alloc] init];
    [cloudItems addObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"Notifications.TelegramTones")]];
    
    NSMutableArray *modernItems = [[NSMutableArray alloc] init];
    [modernItems addObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"Notifications.AlertTones")]];
    if (_defaultSoundId != nil)
        [modernItems addObject:[self checkItemWithTitle:[NSString stringWithFormat:TGLocalized(@"UserInfo.NotificationsDefaultSound"), [TGAlertSoundController soundNameFromId:_defaultSoundId.intValue]] soundId:nil]];
    
    NSMutableArray *classicItems = [[NSMutableArray alloc] init];
    [classicItems addObject:[[TGHeaderCollectionItem alloc] initWithTitle:TGLocalized(@"Notifications.ClassicTones")]];
    
    for (NSDictionary *soundInfo in _soundInfoList)
    {
        NSMutableArray *items = [soundInfo[@"groupId"] intValue] == 0 ? modernItems : classicItems;
        [items addObject:[self checkItemWithTitle:soundInfo[@"title"] soundId:soundInfo[@"soundId"]]];
    }
    
    bool selectionIsListed = !_hasExplicitSelection || ![TGRingtoneStore isCloudSoundId:_currentSoundId.intValue];
    for (TGRingtone *ringtone in _ringtones)
    {
        if (_currentSoundId.intValue == ringtone.soundId)
            selectionIsListed = true;
        if (ringtone.isBundledByTelegram)
            [modernItems addObject:[self checkItemWithTitle:ringtone.title soundId:@(ringtone.soundId)]];
        else
            [cloudItems addObject:[self cloudItemForRingtone:ringtone]];
    }
    if (!selectionIsListed)
        [cloudItems addObject:[self checkItemWithTitle:[TGRingtoneStore titleForSoundId:_currentSoundId.intValue] soundId:_currentSoundId]];
    
    TGButtonCollectionItem *uploadItem = [[TGButtonCollectionItem alloc] initWithTitle:TGLocalized(@"Notifications.UploadSound") action:@selector(uploadPressed)];
    uploadItem.deselectAutomatically = true;
    uploadItem.leftInset = 44.0f;
    [cloudItems addObject:uploadItem];
    [cloudItems addObject:[[TGCommentCollectionItem alloc] initWithText:TGLocalized(@"Notifications.MessageSoundInfo")]];
    
    [_cloudSection replaceItems:cloudItems];
    [_modernSection replaceItems:modernItems];
    [_classicSection replaceItems:classicItems.count > 1 ? classicItems : @[]];
}

- (bool)isSoundIdSelected:(NSNumber *)soundId
{
    if (!_hasExplicitSelection || soundId == nil)
        return !_hasExplicitSelection && soundId == nil;
    return _currentSoundId.intValue == soundId.intValue;
}

- (TGCheckCollectionItem *)checkItemWithTitle:(NSString *)title soundId:(NSNumber *)soundId
{
    TGCheckCollectionItem *item = [[TGCheckCollectionItem alloc] initWithTitle:title action:@selector(tonePressed:)];
    item.isChecked = [self isSoundIdSelected:soundId];
    item.userInfo = soundId;
    return item;
}

- (TGCloudToneCollectionItem *)cloudItemForRingtone:(TGRingtone *)ringtone
{
    TGCloudToneCollectionItem *item = [[TGCloudToneCollectionItem alloc] initWithTitle:ringtone.title];
    item.isChecked = [self isSoundIdSelected:@(ringtone.soundId)];
    __weak TGAlertSoundController *weakSelf = self;
    item.selected = ^(__unused TGCloudToneCollectionItem *selectedItem)
    {
        __strong TGAlertSoundController *strongSelf = weakSelf;
        [strongSelf selectSoundId:@(ringtone.soundId)];
    };
    item.requestDelete = ^(__unused TGCloudToneCollectionItem *deletedItem)
    {
        __strong TGAlertSoundController *strongSelf = weakSelf;
        [strongSelf confirmDeletingRingtone:ringtone];
    };
    return item;
}

+ (NSString *)soundNameFromId:(int)soundId
{
    if ([TGRingtoneStore isCloudSoundId:soundId])
        return [TGRingtoneStore titleForSoundId:soundId];
    if (soundId == 0 || soundId == 1)
        return [TGAppDelegateInstance modernAlertSoundTitles][soundId];
    else if (soundId >= 2 && soundId <= 9)
        return [TGAppDelegateInstance classicAlertSoundTitles][MAX(0, soundId - 2)];
    else if (soundId >= 100 && soundId <= 111)
        return [TGAppDelegateInstance modernAlertSoundTitles][soundId - 100 + 1];
    return @"";
}

+ (NSArray *)soundInfoListWithSelectedSoundId:(NSNumber *)selectedSoundId
{
    NSMutableArray *infoList = [[NSMutableArray alloc] init];
    void (^addSounds)(NSArray *, int, int (^)(int)) = ^(NSArray *titles, int groupId, int (^soundIdForIndex)(int))
    {
        int index = 0;
        for (NSString *title in titles)
        {
            int soundId = soundIdForIndex(index++);
            [infoList addObject:@{
                @"title": title,
                @"selected": @(selectedSoundId != nil && selectedSoundId.intValue == soundId),
                @"soundName": [NSString stringWithFormat:@"%d", soundId],
                @"soundId": @(soundId),
                @"groupId": @(groupId)
            }];
        }
    };
    addSounds([TGAppDelegateInstance modernAlertSoundTitles], 0, ^int(int index)
    {
        return index <= 1 ? index : index + 100 - 1;
    });
    addSounds([TGAppDelegateInstance classicAlertSoundTitles], 1, ^int(int index)
    {
        return index + 2;
    });
    return infoList;
}

- (void)cancelPressed
{
    [self.presentingViewController dismissViewControllerAnimated:true completion:nil];
}

- (void)donePressed
{
    NSDictionary *selectedInfo = nil;
    if (_hasExplicitSelection)
    {
        for (NSDictionary *soundInfo in _soundInfoList)
        {
            if ([soundInfo[@"soundId"] intValue] == _currentSoundId.intValue)
                selectedInfo = soundInfo;
        }
        if (selectedInfo == nil)
            selectedInfo = @{@"title": [TGRingtoneStore titleForSoundId:_currentSoundId.intValue], @"soundId": _currentSoundId, @"soundName": [NSString stringWithFormat:@"%d", _currentSoundId.intValue]};
    }
    
    id<TGAlertSoundControllerDelegate> delegate = _delegate;
    if ([delegate respondsToSelector:@selector(alertSoundController:didFinishPickingWithSoundInfo:)])
        [delegate alertSoundController:self didFinishPickingWithSoundInfo:selectedInfo];
    
    [self.presentingViewController dismissViewControllerAnimated:true completion:nil];
}

- (void)tonePressed:(TGCheckCollectionItem *)item
{
    [self selectSoundId:item.userInfo];
}

- (void)selectSoundId:(NSNumber *)soundId
{
    _currentSoundId = soundId;
    _hasExplicitSelection = soundId != nil;
    [self updateCheckmarks];
    
    int playedSoundId = soundId != nil ? soundId.intValue : _defaultSoundId.intValue;
    [_playbackDisposable setDisposable:nil];
    if (playedSoundId != 0)
        [self playSoundId:playedSoundId];
}

- (void)updateCheckmarks
{
    for (TGCollectionMenuSection *section in self.menuSections.sections)
    {
        for (id item in section.items)
        {
            if ([item isKindOfClass:[TGCheckCollectionItem class]])
                ((TGCheckCollectionItem *)item).isChecked = [self isSoundIdSelected:((TGCheckCollectionItem *)item).userInfo];
        }
    }
    NSUInteger index = 1;
    for (TGRingtone *ringtone in _ringtones)
    {
        if (ringtone.isBundledByTelegram)
            continue;
        id item = index < _cloudSection.items.count ? _cloudSection.items[index] : nil;
        if ([item isKindOfClass:[TGCloudToneCollectionItem class]])
            ((TGCloudToneCollectionItem *)item).isChecked = [self isSoundIdSelected:@(ringtone.soundId)];
        index++;
    }
}

- (void)playSoundId:(int)soundId
{
    TGRingtone *selectedRingtone = nil;
    for (TGRingtone *ringtone in _ringtones)
    {
        if (ringtone.soundId == soundId)
            selectedRingtone = ringtone;
    }
    NSString *soundName = [NSString stringWithFormat:@"%d", soundId];
    if (selectedRingtone == nil)
    {
        [TGAppDelegateInstance playNotificationSound:soundName];
        return;
    }
    [_playbackDisposable setDisposable:[[[TGRingtoneStore downloadedSoundForRingtone:selectedRingtone] deliverOn:[SQueue mainQueue]] startWithNext:^(__unused id url)
    {
        [TGAppDelegateInstance playNotificationSound:soundName];
    }]];
}

#pragma mark -

- (void)confirmDeletingRingtone:(TGRingtone *)ringtone
{
    NSString *text = [[NSString stringWithFormat:TGLocalized(@"PeerInfo.DeleteToneText"), ringtone.title] stringByReplacingOccurrencesOfString:@"**" withString:@""];
    __weak TGAlertSoundController *weakSelf = self;
    [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"PeerInfo.DeleteToneTitle") message:text cancelButtonTitle:TGLocalized(@"Common.Cancel") okButtonTitle:TGLocalized(@"Common.Delete") destructive:true completionBlock:^(bool okButtonPressed)
    {
        __strong TGAlertSoundController *strongSelf = weakSelf;
        if (okButtonPressed)
            [strongSelf deleteRingtone:ringtone];
    } disableKeyboardWorkaround:false];
}

- (void)deleteRingtone:(TGRingtone *)ringtone
{
    if (_currentSoundId.intValue == ringtone.soundId)
    {
        _currentSoundId = _defaultSoundId != nil ? nil : @1;
        _hasExplicitSelection = _currentSoundId != nil;
    }
    NSMutableArray *remainingRingtones = [[NSMutableArray alloc] initWithArray:_ringtones];
    [remainingRingtones removeObject:ringtone];
    [self applyRingtones:remainingRingtones];
    [self updateRingtonesWithSignal:[TGRingtoneStore removeRingtone:ringtone] completion:nil];
}

- (void)updateRingtonesWithSignal:(SSignal *)signal completion:(void (^)(void))completion
{
    __weak TGAlertSoundController *weakSelf = self;
    [_updateDisposable setDisposable:[[signal deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *ringtones)
    {
        __strong TGAlertSoundController *strongSelf = weakSelf;
        [strongSelf applyRingtones:ringtones];
        if (completion != nil)
            completion();
    } error:^(id error)
    {
        [TGAlertSoundController presentSaveError:error fileName:nil];
    } completed:nil]];
}

+ (void)presentSaveError:(id)error fileName:(NSString *)fileName
{
    NSString *title = nil;
    NSString *text = TGLocalized(@"Login.UnknownError");
    if ([error isEqual:TGRingtoneErrorTooLarge])
    {
        title = TGLocalized(@"Notifications.UploadError.TooLarge.Title");
        text = [NSString stringWithFormat:TGLocalized(@"Notifications.UploadError.TooLarge.Text"), [TGStringUtils stringForFileSize:[TGRingtoneStore maximumSize]]];
    }
    else if ([error isEqual:TGRingtoneErrorTooLong])
    {
        title = [NSString stringWithFormat:TGLocalized(@"Notifications.UploadError.TooLong.Title"), fileName == nil ? @"" : fileName];
        text = [NSString stringWithFormat:TGLocalized(@"Notifications.UploadError.TooLong.Text"), [NSString stringWithFormat:@"%d:%02d", [TGRingtoneStore maximumDuration] / 60, [TGRingtoneStore maximumDuration] % 60]];
    }
    [TGCustomAlertView presentAlertWithTitle:title message:text cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
}

#pragma mark -

- (bool)supportsUpload
{
    return OGPlatformSupportsDocumentPicker();
}

- (void)selectSoundInChats
{
    TGRingtoneChatFilesController *filesController = [[TGRingtoneChatFilesController alloc] init];
    __weak TGAlertSoundController *weakSelf = self;
    filesController.documentSelected = ^(TGDocumentMediaAttachment *document)
    {
        __strong TGAlertSoundController *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        NSString *title = [TGRingtone titleForDocument:document];
        [strongSelf.navigationController popToViewController:strongSelf animated:true];
        [strongSelf addRingtoneWithSignal:[TGRingtoneStore saveDocument:document] title:title];
    };
    [self.navigationController pushViewController:filesController animated:true];
}

- (void)uploadPressed
{
    if (![self supportsUpload])
    {
        [self selectSoundInChats];
        return;
    }
    UIDocumentPickerViewController *documentPicker = [[UIDocumentPickerViewController alloc] initWithDocumentTypes:@[(__bridge NSString *)kUTTypeMP3] inMode:UIDocumentPickerModeImport];
    documentPicker.delegate = self;
    if (TGIsPad())
        documentPicker.modalPresentationStyle = UIModalPresentationFormSheet;
    [self presentViewController:documentPicker animated:true completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)__unused controller didPickDocumentAtURL:(NSURL *)url
{
    NSString *fileName = [url.path lastPathComponent];
    [self addRingtoneWithSignal:[TGRingtoneStore uploadRingtoneAtPath:url.path fileName:fileName] title:[fileName stringByDeletingPathExtension]];
}

- (void)addRingtoneWithSignal:(SSignal *)signal title:(NSString *)title
{
    TGProgressWindow *progressWindow = [[TGProgressWindow alloc] init];
    [progressWindow show:true];
    
    __weak TGAlertSoundController *weakSelf = self;
    [_updateDisposable setDisposable:[[[signal startOn:[SQueue concurrentDefaultQueue]] deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *ringtones)
    {
        __strong TGAlertSoundController *strongSelf = weakSelf;
        [strongSelf applyRingtones:ringtones];
        [progressWindow dismiss:true];
        NSString *text = [[NSString stringWithFormat:TGLocalized(@"Notifications.UploadSuccess.Text"), title] stringByReplacingOccurrencesOfString:@"**" withString:@""];
        [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"Notifications.UploadSuccess.Title") message:text cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    } error:^(id error)
    {
        [progressWindow dismiss:true];
        [TGAlertSoundController presentSaveError:error fileName:title];
    } completed:nil]];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray *)urls
{
    if (urls.count != 0)
        [self documentPicker:controller didPickDocumentAtURL:urls[0]];
}

@end
