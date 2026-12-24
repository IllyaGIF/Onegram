#ifndef OG_LEGACY_RTC_SUPPORT_H
#define OG_LEGACY_RTC_SUPPORT_H

#include <sstream>
#include <memory>
#include <string>

namespace og_compat_rtc {

struct LogSink {
	template <class Anything>
	LogSink &operator<<(const Anything &) {
		return *this;
	}
};

} // namespace og_compat_rtc

#define RTC_FATAL() og_compat_rtc::LogSink()

namespace rtc {

enum LoggingSeverity {
	LS_VERBOSE = 0,
	LS_INFO = 1,
	LS_WARNING = 2,
	LS_ERROR = 3
};

struct LogSink {
	virtual ~LogSink() = default;
	virtual void OnLogMessage(const std::string &message) {
	}
	virtual void OnLogMessage(const std::string &message, LoggingSeverity severity) {
	}
	virtual void OnLogMessage(const std::string &message, LoggingSeverity severity, const char *tag) {
	}
};

struct LogMessage {
	static void AddLogToStream(LogSink *sink, LoggingSeverity minimum) {
	}
	static void RemoveLogToStream(LogSink *sink) {
	}
	static void SetLogToStderr(bool enabled) {
	}
	static void LogToDebug(LoggingSeverity minimum) {
	}
};

}

using rtc::LS_INFO;
using rtc::LS_ERROR;
#define RTC_LOG(severity) og_compat_rtc::LogSink()

namespace sigslot { template <typename threading_policy = void> struct has_slots { virtual ~has_slots() = default; }; }

namespace rtc {

struct NetworkMonitorFactory {
	virtual ~NetworkMonitorFactory() = default;
};

struct NetworkRoute { bool connected = false; };

struct SSLFingerprint {
	std::string algorithm, digest;

	SSLFingerprint() = default;

	explicit SSLFingerprint(const std::string &algorithmName) : algorithm(algorithmName) {
	}
};

}

#endif
