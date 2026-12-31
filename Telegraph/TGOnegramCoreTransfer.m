#import "TGOnegramCoreTransfer.h"

#import <UIKit/UIKit.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"

#import "TGCrashReportCenter.h"
#import "TGCustomAlertView.h"

#import "../OnegramCore/OGCoreTransfer.h"
#import "../OnegramPlatform/OGPlatformVersion.h"

static NSString *const TGOnegramCorePendingReportKey = @"OnegramCorePendingReport";
static bool TGOnegramCoreReportSending = false;

@implementation TGOnegramCoreTransfer

+ (bool)canHandleURL:(NSURL *)url sourceApplication:(NSString *)sourceApplication
{
    if ([OGCoreTransfer keyFromRequest:url] == nil && ![OGCoreTransfer isReportRequest:url])
        return false;
    return sourceApplication.length == 0 || [sourceApplication hasPrefix:OGCoreTransferCoreIdentifier];
}

+ (void)confirmRequestForURL:(NSURL *)url
{
    NSData *key = [OGCoreTransfer keyFromRequest:url];
    if (key != nil)
        [self confirmTransferForKey:key];
    else
        [self confirmReport];
}

+ (NSString *)takeReport
{
    bool sharesPasteboard = OGPlatformMajorVersion() < 10;
    UIPasteboard *pasteboard = sharesPasteboard ? [UIPasteboard pasteboardWithName:OGCoreReportPasteboardName create:false] : [UIPasteboard generalPasteboard];
    NSData *data = [pasteboard dataForPasteboardType:OGCoreReportPasteboardType];
    NSString *report = data == nil ? nil : [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    if (sharesPasteboard && pasteboard != nil)
        [UIPasteboard removePasteboardWithName:OGCoreReportPasteboardName];
    return report;
}

+ (void)confirmReport
{
    NSString *report = [self takeReport];
    if (report.length == 0)
        return;
    [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"OnegramCore.ReportTitle") message:TGLocalized(@"OnegramCore.ReportText") cancelButtonTitle:TGLocalized(@"Common.NotNow") okButtonTitle:TGLocalized(@"CrashReport.Send") completionBlock:^(bool okButtonPressed)
    {
        if (!okButtonPressed)
            return;
        [self setPendingReport:report];
        [self sendPendingReport];
    }];
}

+ (void)setPendingReport:(NSString *)report
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if (report == nil)
        [defaults removeObjectForKey:TGOnegramCorePendingReportKey];
    else
        [defaults setObject:report forKey:TGOnegramCorePendingReportKey];
    [defaults synchronize];
}

+ (void)sendPendingReport
{
    NSString *report = [[NSUserDefaults standardUserDefaults] stringForKey:TGOnegramCorePendingReportKey];
    if (report.length == 0 || TGOnegramCoreReportSending)
        return;
    TGOnegramCoreReportSending = true;
    NSDateFormatter *formatter = [[NSDateFormatter alloc] init];
    formatter.locale = [[NSLocale alloc] initWithLocaleIdentifier:@"en_US_POSIX"];
    formatter.dateFormat = @"yyyyMMdd-HHmmss";
    NSString *fileName = [[NSString alloc] initWithFormat:@"onegram-core-%@.txt", [formatter stringFromDate:[NSDate date]]];
    [[[TGCrashReportCenter sendText:report fileName:fileName] deliverOn:[SQueue mainQueue]] startWithNext:nil error:^(__unused id error)
    {
        TGOnegramCoreReportSending = false;
        [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"OnegramCore.ReportTitle") message:TGLocalized(@"CrashReport.Failed") cancelButtonTitle:TGLocalized(@"Common.NotNow") okButtonTitle:TGLocalized(@"CrashReport.Retry") completionBlock:^(bool okButtonPressed)
        {
            if (okButtonPressed)
                [self sendPendingReport];
        }];
    } completed:^
    {
        TGOnegramCoreReportSending = false;
        NSString *pending = [[NSUserDefaults standardUserDefaults] stringForKey:TGOnegramCorePendingReportKey];
        if (![pending isEqualToString:report])
        {
            [self sendPendingReport];
            return;
        }
        [self setPendingReport:nil];
        [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"OnegramCore.ReportTitle") message:TGLocalized(@"CrashReport.Sent") cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
    }];
}

+ (void)confirmTransferForKey:(NSData *)key
{
    [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"OnegramCore.TransferTitle") message:TGLocalized(@"OnegramCore.TransferText") cancelButtonTitle:TGLocalized(@"Common.NotNow") okButtonTitle:TGLocalized(@"OnegramCore.TransferAccept") completionBlock:^(bool okButtonPressed)
    {
        if (okButtonPressed)
            [self sendSettingsForKey:key];
    }];
}

+ (void)sendSettingsForKey:(NSData *)key
{
    NSError *error = nil;
    NSData *sealed = [OGCoreTransfer sealedSettingsForKey:key error:&error];
    if (sealed == nil)
    {
        [self presentFailure:error.localizedDescription];
        return;
    }
    bool sharesPasteboard = OGPlatformMajorVersion() < 10;
    if (sharesPasteboard)
    {
        [UIPasteboard removePasteboardWithName:OGCoreTransferPasteboardName];
        UIPasteboard *pasteboard = [UIPasteboard pasteboardWithName:OGCoreTransferPasteboardName create:true];
        pasteboard.persistent = true;
        [pasteboard setData:sealed forPasteboardType:OGCoreTransferPasteboardType];
    }
    if (![[UIApplication sharedApplication] openURL:[OGCoreTransfer responseWithSealedSettings:sharesPasteboard ? nil : sealed]])
    {
        if (sharesPasteboard)
            [UIPasteboard removePasteboardWithName:OGCoreTransferPasteboardName];
        [self presentFailure:TGLocalized(@"OnegramCore.TransferNoCore")];
    }
}

+ (void)presentFailure:(NSString *)text
{
    [TGCustomAlertView presentAlertWithTitle:TGLocalized(@"OnegramCore.TransferTitle") message:text cancelButtonTitle:TGLocalized(@"Common.OK") okButtonTitle:nil completionBlock:nil];
}

@end
