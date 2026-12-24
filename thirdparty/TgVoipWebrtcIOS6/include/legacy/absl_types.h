#ifndef OG_LEGACY_ABSL_TYPES_H
#define OG_LEGACY_ABSL_TYPES_H

#include <new>
#include <stddef.h>
#include <utility>

namespace absl {

struct nullopt_t {
	struct Token {
	};

	constexpr explicit nullopt_t(Token) {
	}
};

constexpr nullopt_t nullopt{nullopt_t::Token()};

template <typename T> class optional {
public:
	optional() : _hasValue(false) {
	}

	optional(nullopt_t) : _hasValue(false) {
	}

	optional(const T &source) : _hasValue(false) {
		emplaceFrom(source);
	}

	optional(T &&source) : _hasValue(false) {
		emplaceFrom(std::move(source));
	}

	optional(const optional &other) : _hasValue(false) {
		if (other._hasValue) {
			emplaceFrom(*other.pointer());
		}
	}

	optional(optional &&other) : _hasValue(false) {
		if (other._hasValue) {
			emplaceFrom(std::move(*other.pointer()));
		}
	}

	~optional() {
		clear();
	}

	optional &operator=(nullopt_t) { clear(); return *this; }

	optional &operator=(const optional &source) {
		if (this == &source) {
			return *this;
		}
		clear();
		if (source._hasValue) {
			emplaceFrom(*source.pointer());
		}
		return *this;
	}

	explicit operator bool() const { return _hasValue; }
	bool has_value() const { return _hasValue; }

	T &value() { return *pointer(); }
	const T &value() const { return *pointer(); }
	T &operator*() { return *pointer(); }
	const T &operator*() const { return *pointer(); }
	T *operator->() { return pointer(); }
	const T *operator->() const { return pointer(); }

private:
	T *pointer() { return reinterpret_cast<T *>(&_buffer); }
	const T *pointer() const { return reinterpret_cast<const T *>(&_buffer); }

	template <class Source>
	void emplaceFrom(Source &&source) {
		::new (static_cast<void *>(&_buffer)) T(std::forward<Source>(source));
		_hasValue = true;
	}

	void clear() {
		if (_hasValue) {
			pointer()->~T();
			_hasValue = false;
		}
	}

	bool _hasValue;
	typename std::aligned_storage<sizeof(T), alignof(T)>::type _buffer;
};

template <typename T, typename... Args>
optional<T> make_optional(Args &&... args) {
	return optional<T>(T(std::forward<Args>(args)...));
}

namespace og_variant_detail {

constexpr size_t largestOf(size_t only) {
	return only;
}

template <class... Rest>
constexpr size_t largestOf(size_t first, size_t second, Rest... rest) {
	return largestOf(first > second ? first : second, rest...);
}

template <class Target, class... Alternatives>
struct SlotLookup;

template <class Target>
struct SlotLookup<Target> {
	static const int value = -1;
};

template <class Target, class Head, class... Tail>
struct SlotLookup<Target, Head, Tail...> {
	static const int deeper = SlotLookup<Target, Tail...>::value;
	static const int value = std::is_same<Target, Head>::value ? 0 : (deeper < 0 ? -1 : deeper + 1);
};

template <class T>
void destroyAt(void *place) {
	static_cast<T *>(place)->~T();
}

template <class T>
void copyInto(const void *source, void *place) {
	new (place) T(*static_cast<const T *>(source));
}

struct SlotOps {
	void (*destroy)(void *place);
	void (*copy)(const void *source, void *place);
};

template <class... Alternatives>
const SlotOps &opsFor(int slot) {
	static const SlotOps table[] = {{&destroyAt<Alternatives>, &copyInto<Alternatives>}...};
	return table[slot];
}

} // namespace og_variant_detail

template <typename... Ts>
class variant {
public:
	variant() : _slot(-1) {
	}

	template <class T>
	variant(const T &value) : _slot(-1) {
		store(value);
	}

	template <class T, typename std::enable_if<!std::is_same<typename std::decay<T>::type, variant>::value, int>::type = 0>
	variant(T &&value) : _slot(-1) {
		store(std::forward<T>(value));
	}

	variant(const variant &other) : _slot(other._slot) {
		copyContentsFrom(other);
	}

	~variant() {
		clear();
	}

	variant &operator=(const variant &source) {
		if (this == &source) {
			return *this;
		}
		clear();
		_slot = source._slot;
		copyContentsFrom(source);
		return *this;
	}

	template <class T, typename std::enable_if<!std::is_same<typename std::decay<T>::type, variant>::value, int>::type = 0>
	variant &operator=(T &&replacement) {
		store(std::forward<T>(replacement));
		return *this;
	}

	int index() const { return _slot; }

	template <class T>
	T *get_if() { return isActive<T>() ? reinterpret_cast<T *>(&_bytes) : nullptr; }

	template <class T>
	const T *get_if() const { return isActive<T>() ? reinterpret_cast<const T *>(&_bytes) : nullptr; }

private:
	template <class T>
	bool isActive() const {
		return _slot == og_variant_detail::SlotLookup<T, Ts...>::value;
	}

	void copyContentsFrom(const variant &other) {
		if (other._slot < 0) {
			return;
		}
		og_variant_detail::opsFor<Ts...>(other._slot).copy(&other._bytes, &_bytes);
	}

	template <class T>
	void store(T &&value) {
		typedef typename std::decay<T>::type Stored;
		static_assert(og_variant_detail::SlotLookup<Stored, Ts...>::value >= 0, "type is not in absl::variant");
		clear();
		_slot = og_variant_detail::SlotLookup<Stored, Ts...>::value;
		::new (static_cast<void *>(&_bytes)) Stored(std::forward<T>(value));
	}

	void clear() {
		if (_slot < 0) {
			return;
		}
		og_variant_detail::opsFor<Ts...>(_slot).destroy(&_bytes);
		_slot = -1;
	}

	int _slot;
	typename std::aligned_storage<og_variant_detail::largestOf(sizeof(Ts)...), og_variant_detail::largestOf(alignof(Ts)...)>::type _bytes;
};

template <typename T, typename... Ts>
T *get_if(variant<Ts...> *source) {
	return source != nullptr ? source->template get_if<T>() : nullptr;
}

template <typename T, typename... Ts>
const T *get_if(const variant<Ts...> *source) {
	return source != nullptr ? source->template get_if<T>() : nullptr;
}

}

#endif
