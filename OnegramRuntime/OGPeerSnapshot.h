#ifndef OGPeerSnapshot_h
#define OGPeerSnapshot_h

#import <Foundation/Foundation.h>

#define OGPeerSnapshotUserKey @"userId"
#define OGPeerSnapshotDialogsKey @"dialogs"
#define OGPeerSnapshotContactsKey @"contacts"
#define OGPeerSnapshotPeerIdKey @"id"
#define OGPeerSnapshotAccessHashKey @"accessHash"
#define OGPeerSnapshotTitleKey @"title"
#define OGPeerSnapshotPhoneKey @"phone"
#define OGPeerSnapshotAvatarKey @"avatar"

#ifdef __cplusplus
extern "C" {
#endif

extern bool OGPeerSnapshotStore(NSDictionary *snapshot, NSData *authorizationKey);
extern NSDictionary *OGPeerSnapshotLoad(NSData *authorizationKey);
extern void OGPeerSnapshotRemove(void);

#ifdef __cplusplus
}
#endif

#endif
