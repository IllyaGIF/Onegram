#ifndef OG_LEGACY_RTC_BUFFERS_H
#define OG_LEGACY_RTC_BUFFERS_H

#include <stdint.h>
#include <algorithm>
#include <string>
#include <vector>

namespace rtc {

static inline uint32_t HostToNetwork32(uint32_t host) {
	const uint32_t lowByte = (host & 0xffU) << 24;
	const uint32_t secondByte = (host & 0xff00U) << 8;
	const uint32_t thirdByte = (host >> 8) & 0xff00U;
	const uint32_t highByte = host >> 24;
	return lowByte | secondByte | thirdByte | highByte;
}

static inline uint32_t NetworkToHost32(uint32_t network) {
	return HostToNetwork32(network);
}

template <typename T>
class ArrayView final {
public:
	ArrayView(T *begin, size_t count) : _begin(begin), _count(count) { }

	size_t size() const { return _count; }
	T *data() const { return _begin; }

private:
	T *_begin;
	size_t _count;
};

class ByteBufferWriter final {
public:
	size_t Length() const { return _buffer.size(); }

	const char *Data() const { return _buffer.empty() ? nullptr : reinterpret_cast<const char *>(&_buffer[0]); }

	void WriteUInt8(uint8_t value) { appendInteger(value, 1); }
	void WriteUInt16(uint16_t value) { appendInteger(value, 2); }
	void WriteUInt32(uint32_t value) { appendInteger(value, 4); }

	void WriteString(const std::string &text) {
		_buffer.insert(_buffer.end(), text.begin(), text.end());
	}

	void WriteBytes(const uint8_t *bytes, size_t count) {
		if (bytes != nullptr && count != 0) {
			_buffer.insert(_buffer.end(), bytes, bytes + count);
		}
	}

private:
	void appendInteger(uint32_t value, int width) {
		for (int index = width - 1; index >= 0; index--) {
			_buffer.push_back(static_cast<uint8_t>(value >> (index * 8)));
		}
	}

	std::vector<uint8_t> _buffer;
};

class ByteBufferReader final {
public:
	ByteBufferReader(const char *data, size_t length) : _cursor(reinterpret_cast<const uint8_t *>(data)), _limit(_cursor + length) { }
	explicit ByteBufferReader(ArrayView<const uint8_t> bytes) : _cursor(bytes.data()), _limit(_cursor + bytes.size()) { }

	const uint8_t *Data() const { return _cursor; }
	size_t Length() const { return static_cast<size_t>(_limit - _cursor); }

	void Consume(size_t count) { _cursor += std::min(count, Length()); }

	bool ReadUInt8(uint8_t *out) {
		uint32_t value = 0;
		if (!takeInteger(&value, 1)) {
			return false;
		}
		*out = static_cast<uint8_t>(value);
		return true;
	}

	bool ReadUInt16(uint16_t *out) {
		uint32_t value = 0;
		if (!takeInteger(&value, 2)) {
			return false;
		}
		*out = static_cast<uint16_t>(value);
		return true;
	}

	bool ReadUInt32(uint32_t *out) { return takeInteger(out, 4); }

	bool ReadString(std::string *out, size_t count) {
		if (count > Length()) {
			return false;
		}
		out->assign(reinterpret_cast<const char *>(_cursor), count);
		_cursor += count;
		return true;
	}

	bool ReadBytes(ArrayView<uint8_t> destination) {
		if (destination.size() > Length()) {
			return false;
		}
		std::copy(_cursor, _cursor + destination.size(), destination.data());
		_cursor += destination.size();
		return true;
	}

private:
	bool takeInteger(uint32_t *out, size_t width) {
		if (width > Length()) {
			return false;
		}
		uint32_t value = 0;
		for (size_t index = 0; index < width; index++) {
			value = (value << 8) | _cursor[index];
		}
		*out = value;
		_cursor += width;
		return true;
	}

	const uint8_t *_cursor;
	const uint8_t *_limit;
};

namespace og_buffer_detail {

class ByteStore {
public:
	size_t size() const { return _storage.size(); }
	void SetSize(size_t count) { _storage.resize(count); }

	uint8_t *data() { return head(); }
	const uint8_t *data() const { return head(); }
	const uint8_t *cdata() const { return head(); }
	uint8_t *MutableData() { return head(); }

	void AppendData(const uint8_t *source, size_t count) {
		if (source != nullptr && count != 0) {
			_storage.insert(_storage.end(), source, source + count);
		}
	}

	void AppendData(const char *source, size_t count) {
		AppendData(reinterpret_cast<const uint8_t *>(source), count);
	}

	void AppendData(const ByteStore &other) {
		AppendData(other.head(), other.size());
	}

protected:
	ByteStore() = default;
	explicit ByteStore(size_t count) : _storage(count) { }
	ByteStore(const uint8_t *source, size_t count) : _storage(source, source + count) { }

private:
	uint8_t *head() { return _storage.empty() ? nullptr : &_storage[0]; }
	const uint8_t *head() const { return _storage.empty() ? nullptr : &_storage[0]; }

	std::vector<uint8_t> _storage;
};

}

class CopyOnWriteBuffer : public og_buffer_detail::ByteStore {
public:
	CopyOnWriteBuffer() = default;
	explicit CopyOnWriteBuffer(size_t count) : ByteStore(count) { }
	CopyOnWriteBuffer(const uint8_t *source, size_t count) : ByteStore(source, count) { }
};

class Buffer final : public CopyOnWriteBuffer {
public:
	Buffer() = default;
	explicit Buffer(size_t count) : CopyOnWriteBuffer(count) { }
	Buffer(const uint8_t *source, size_t count) : CopyOnWriteBuffer(source, count) { }
};

struct PacketOptions { int packet_id = 0; };

struct SentPacket { int packet_id = 0; int64_t send_time_ms = 0; };

class Socket {
public:
	enum Option {
		OPT_DUMMY
	};
};

inline int64_t TimeMillis() { return 0; }

class PacketTransportInternal {
public:
	virtual ~PacketTransportInternal() = default;

	virtual bool writable() const {
		return false;
	}

	virtual bool receiving() const {
		return false;
	}

	virtual int GetError() {
		return 0;
	}

	virtual int SetOption(Socket::Option, int) {
		return 0;
	}

	virtual bool GetOption(Socket::Option, int *) {
		return false;
	}

	virtual int SendPacket(const char *, size_t, const PacketOptions &, int flags = 0) {
		return -1;
	}

	virtual const std::string &transport_name() const { static const std::string noName; return noName; }
};

}

#endif
