#ifndef OG_LEGACY_WEBRTC_API_H
#define OG_LEGACY_WEBRTC_API_H

#include <map>
#include <memory>
#include <stdint.h>
#include <string>

struct OGCompatInert {
	virtual ~OGCompatInert() = default;
};

namespace cricket {

struct Candidate {
	Candidate() = default;

	void FromString(const std::string &text) { _text = text; }
	std::string ToString() const { return _text; }

private:
	std::string _text;
};

struct MediaChannel {
	virtual ~MediaChannel() = default;
};

class RelayPortFactoryInterface : public OGCompatInert {
};

class BasicPortAllocator : public OGCompatInert {
};

class P2PTransportChannel : public OGCompatInert {
};

}

namespace rtc {

class BasicPacketSocketFactory : public OGCompatInert {
};

class BasicNetworkManager : public OGCompatInert {
};

}

namespace webrtc {

class AsyncDnsResolverFactoryInterface { public: virtual ~AsyncDnsResolverFactoryInterface() = default; };

class BasicAsyncResolverFactory : public AsyncDnsResolverFactoryInterface { };

struct JsepIceCandidate {
	JsepIceCandidate(const std::string &, int) { }

	const cricket::Candidate &candidate() const { return _stored; }

	void SetCandidate(const cricket::Candidate &replacement) { _stored = replacement; }

	bool Initialize(const std::string &sdp, void *) {
		_stored.FromString(sdp);
		return true;
	}

	bool ToString(std::string *out) const {
		if (out != nullptr) {
			*out = _stored.ToString();
		}
		return true;
	}

private:
	cricket::Candidate _stored;
};

struct RtpExtension {
	static const char *kAbsSendTimeUri, *kTransportSequenceNumberUri, *kVideoRotationUri;

	std::string uri;
	int id = 0;

	RtpExtension() = default;

	RtpExtension(const std::string &extensionUri, int extensionId) : uri(extensionUri), id(extensionId) { }

	bool operator==(const RtpExtension &other) const { return id == other.id && uri == other.uri; }
	bool operator!=(const RtpExtension &other) const { return !(*this == other); }
};

typedef std::map<std::string, std::string> SdpFormatParameters;

class SdpVideoFormat {
public:
	std::string name;
	SdpFormatParameters parameters;

	SdpVideoFormat() = default;

	explicit SdpVideoFormat(const std::string &codecName) : name(codecName) { }
};

struct FieldTrialsView {
	virtual ~FieldTrialsView() = default;
};

struct FieldTrialBasedConfig : FieldTrialsView {
};

struct Environment {
	Environment() = default;
};

class Call {
public:
	virtual ~Call() = default;
};

struct MediaFactory {
	virtual ~MediaFactory() = default;
};

struct RtpSenderInterface {
	virtual ~RtpSenderInterface() = default;
};

struct SctpDataChannel {
	virtual ~SctpDataChannel() = default;
};

struct TimeDelta {
	static TimeDelta Millis(int64_t value) { return TimeDelta(value); }
	int64_t ms() const { return _milliseconds; }

private:
	explicit TimeDelta(int64_t value) : _milliseconds(value) { }
	int64_t _milliseconds;
};

class TurnCustomizer : public OGCompatInert {
};

}

#endif
