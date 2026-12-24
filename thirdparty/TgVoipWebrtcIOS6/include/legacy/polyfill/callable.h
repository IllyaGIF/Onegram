#ifndef OG_LEGACY_POLYFILL_CALLABLE_H
#define OG_LEGACY_POLYFILL_CALLABLE_H

#include <functional>
#include <tr1/functional>
#include <sstream>
#include <string>

namespace std {

template <class Signature>
using function = tr1::function<Signature>;

template <class T>
string to_string(const T &value) {
    ostringstream stream;
    stream << value;
    return stream.str();
}

}

#endif
