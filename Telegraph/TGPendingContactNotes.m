#import "TGPendingContactNotes.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGSynchronizeContactsActor.h"
#import "TGProfileSignals.h"

static NSString *const TGPendingContactNotesKey = @"Onegram.Contacts.PendingNotes";

@implementation TGPendingContactNotes

+ (NSString *)keyForPhoneNumber:(NSString *)phoneNumber
{
    return [[NSString alloc] initWithFormat:@"%d", phoneMatchHash(phoneNumber)];
}

+ (void)updateNotes:(void (^)(NSMutableDictionary *notes))change
{
    @synchronized(self)
    {
        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
        NSMutableDictionary *notes = [[NSMutableDictionary alloc] initWithDictionary:[defaults dictionaryForKey:TGPendingContactNotesKey] ?: @{}];
        change(notes);
        if (notes.count == 0)
            [defaults removeObjectForKey:TGPendingContactNotesKey];
        else
            [defaults setObject:notes forKey:TGPendingContactNotesKey];
        [defaults synchronize];
    }
}

+ (void)setNote:(NSString *)note forPhoneNumbers:(NSArray *)phoneNumbers
{
    if (note.length == 0 || phoneNumbers.count == 0)
        return;
    [self updateNotes:^(NSMutableDictionary *notes)
    {
        for (NSString *phoneNumber in phoneNumbers)
            notes[[self keyForPhoneNumber:phoneNumber]] = note;
    }];
}

+ (void)contactsImported:(NSArray *)importedPhones requestedPhoneNumbers:(NSArray *)requestedPhoneNumbers
{
    if ([[NSUserDefaults standardUserDefaults] dictionaryForKey:TGPendingContactNotesKey].count == 0)
        return;
    NSMutableDictionary *noteByUserId = [[NSMutableDictionary alloc] init];
    [self updateNotes:^(NSMutableDictionary *notes)
    {
        for (TGImportedPhone *importedPhone in importedPhones)
        {
            NSString *note = notes[[self keyForPhoneNumber:importedPhone.phone]];
            if (note != nil)
                noteByUserId[@(importedPhone.user_id)] = note;
        }
        for (NSString *phoneNumber in requestedPhoneNumbers)
            [notes removeObjectForKey:[self keyForPhoneNumber:phoneNumber]];
    }];
    [noteByUserId enumerateKeysAndObjectsUsingBlock:^(NSNumber *userId, NSString *note, __unused BOOL *stop)
    {
        [[TGProfileSignals updateNote:note forUserId:userId.longLongValue] startWithNext:nil];
    }];
}

@end
