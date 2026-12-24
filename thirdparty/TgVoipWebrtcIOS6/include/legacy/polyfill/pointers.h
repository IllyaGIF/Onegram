#ifndef OG_LEGACY_POLYFILL_POINTERS_H
#define OG_LEGACY_POLYFILL_POINTERS_H

#include <memory>
#include <tr1/memory>

#include "traits.h"

namespace std {

typedef decltype(nullptr) nullptr_t;

template <class T>
using shared_ptr = tr1::shared_ptr<T>;

template <class T>
using weak_ptr = tr1::weak_ptr<T>;

template <class T>
using enable_shared_from_this = tr1::enable_shared_from_this<T>;

using tr1::static_pointer_cast;

template <class T>
class unique_ptr {
public:
    typedef T element_type;

    unique_ptr() : _ptr(NULL) {}
    unique_ptr(nullptr_t) : _ptr(NULL) {}
    explicit unique_ptr(T *ptr) : _ptr(ptr) {}

    unique_ptr(unique_ptr &&other) : _ptr(other.release()) {}

    template <class U>
    unique_ptr(unique_ptr<U> &&other) : _ptr(other.release()) {}

    ~unique_ptr() {
        delete _ptr;
    }

    unique_ptr &operator=(unique_ptr &&other) {
        if (this != &other)
            reset(other.release());
        return *this;
    }

    template <class U>
    unique_ptr &operator=(unique_ptr<U> &&other) {
        reset(other.release());
        return *this;
    }

    unique_ptr &operator=(nullptr_t) {
        reset();
        return *this;
    }

    T *get() const { return _ptr; }
    T *operator->() const { return _ptr; }
    T &operator*() const { return *_ptr; }
    explicit operator bool() const { return _ptr != NULL; }

    T *release() {
        T *result = _ptr;
        _ptr = NULL;
        return result;
    }

    void reset(T *ptr = NULL) {
        if (_ptr != ptr) {
            delete _ptr;
            _ptr = ptr;
        }
    }

    void swap(unique_ptr &other) {
        T *tmp = _ptr;
        _ptr = other._ptr;
        other._ptr = tmp;
    }

private:
    unique_ptr(const unique_ptr &) = delete;
    unique_ptr &operator=(const unique_ptr &) = delete;
    T *_ptr;
};

template <class T, class... Params>
unique_ptr<T> make_unique(Params &&... params) {
    return unique_ptr<T>(new T(forward<Params>(params)...));
}

template <class T, class... Params>
shared_ptr<T> make_shared(Params &&... params) {
    return shared_ptr<T>(new T(forward<Params>(params)...));
}

}

#endif
