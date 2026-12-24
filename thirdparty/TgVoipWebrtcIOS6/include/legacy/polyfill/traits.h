#ifndef OG_LEGACY_POLYFILL_TRAITS_H
#define OG_LEGACY_POLYFILL_TRAITS_H

#include <stddef.h>

namespace std {

template <class T, T V>
struct integral_constant {
    static const T value = V;
    typedef T value_type;
    typedef integral_constant type;
    operator value_type() const { return value; }
};

typedef integral_constant<bool, true> true_type;
typedef integral_constant<bool, false> false_type;

template <class T, class U>
struct is_same : false_type {};

template <class T>
struct is_same<T, T> : true_type {};

template <bool Condition, class Result = void>
struct enable_if {};

template <class Result>
struct enable_if<true, Result> { typedef Result type; };

template <bool Condition, class Result = void>
using enable_if_t = typename enable_if<Condition, Result>::type;

template <class T>
struct remove_reference { typedef T type; };

template <class T>
struct remove_reference<T &> { typedef T type; };

template <class T>
struct remove_reference<T &&> { typedef T type; };

template <class T>
struct remove_const { typedef T type; };

template <class T>
struct remove_const<const T> { typedef T type; };

template <class T>
struct remove_volatile { typedef T type; };

template <class T>
struct remove_volatile<volatile T> { typedef T type; };

template <class T>
struct remove_cv {
    typedef typename remove_volatile<typename remove_const<T>::type>::type type;
};

template <class T>
struct decay {
    typedef typename remove_cv<typename remove_reference<T>::type>::type type;
};

template <class T>
using decay_t = typename decay<T>::type;

template <size_t Len, size_t Align>
struct aligned_storage {
    struct type {
        unsigned char data[Len];
    } __attribute__((aligned(Align)));
};

template <class T>
typename remove_reference<T>::type &&move(T &&value) {
    return static_cast<typename remove_reference<T>::type &&>(value);
}

template <class T>
T &&forward(typename remove_reference<T>::type &value) {
    return static_cast<T &&>(value);
}

template <class T>
T &&forward(typename remove_reference<T>::type &&value) {
    return static_cast<T &&>(value);
}

template <class T>
typename remove_reference<T>::type &&declval();

}

#endif
