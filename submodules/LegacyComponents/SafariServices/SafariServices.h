#ifndef OG_COMPAT_SAFARISERVICES_H
#define OG_COMPAT_SAFARISERVICES_H

#import <UIKit/UIKit.h>

#if __IPHONE_OS_VERSION_MAX_ALLOWED < 90000

@protocol SFSafariViewControllerDelegate;

@interface SFSafariViewController : UIViewController
- (instancetype)initWithURL:(NSURL *)URL;
- (instancetype)initWithURL:(NSURL *)URL entersReaderIfAvailable:(BOOL)entersReaderIfAvailable;
@property (nonatomic, unsafe_unretained) id<SFSafariViewControllerDelegate> delegate;
- (NSArray *)previewActionItems;
@end

@protocol SFSafariViewControllerDelegate <NSObject>
@optional
- (void)safariViewControllerDidFinish:(SFSafariViewController *)controller;
@end

#else

#import <SafariServices/SFSafariViewController.h>

#endif

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 70000
#import <SafariServices/SSReadingList.h>
#endif

#endif
