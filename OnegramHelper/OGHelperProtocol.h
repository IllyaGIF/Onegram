#ifndef OGHelperProtocol_h
#define OGHelperProtocol_h

#define OGHelperApplicationBundleIdentifier "dev.IllyaGIF.Onegram"

#define OGHelperApplicationStateNotification "dev.IllyaGIF.Onegram.helper.application"
#define OGHelperAuthInfoChangedNotification "dev.IllyaGIF.Onegram.helper.auth"
#define OGHelperDaemonStateNotification "dev.IllyaGIF.onegramd.state"
#define OGHelperLogSnapshotRequestNotification "dev.IllyaGIF.onegramd.logs.request"
#define OGHelperLogSnapshotFileName "push.log"
#define OGHelperDiagnosticsChangedNotification "dev.IllyaGIF.Onegram.helper.diagnostics"

#define OGHelperAuthInfoDirectoryName "onegram-helper"
#define OGHelperAuthInfoFileName "auth.bin"
#define OGHelperDaemonFlagFileName "secure-daemon.flag"
#define OGHelperDaemonReadyFileName "secure-daemon.ready"
#define OGHelperKeychainService "Onegram.HelperAuthorization.v1"
#define OGHelperKeychainAccessGroup "dev.IllyaGIF.Onegram.helper-shared"
#define OGHelperAppStateFileName "app.flag"
#define OGHelperMuteSettingsFileName "mutes.plist"
#define OGHelperMuteSettingsUserKey "user"
#define OGHelperMuteSettingsPeersKey "peers"

#define OGHelperSharedDirectoryPath "/var/mobile/Library/Onegram"
#define OGHelperDiagnosticsFileName "diagnostics.plist"
#define OGHelperDiagnosticsSettingsPath OGHelperSharedDirectoryPath "/" OGHelperDiagnosticsFileName
#define OGHelperDiagnosticsOnegramKey "Onegram"
#define OGHelperDiagnosticsHelperKey "OnegramHelper"

#define OGHelperLogDirectoryPath "/var/mobile/Library/Logs"
#define OGHelperLogPath OGHelperLogDirectoryPath "/onegramd.log"
#define OGHelperRotatedLogPath OGHelperLogDirectoryPath "/onegramd.log.1"
#define OGHelperStandardErrorLogPath OGHelperLogDirectoryPath "/onegramd.stderr.log"
#define OGHelperCrashReporterPath OGHelperLogDirectoryPath "/CrashReporter"

#define OGHelperDaemonFlagFreshnessSeconds 180.0

#endif
