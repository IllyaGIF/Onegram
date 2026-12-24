#include <istream>
#include <ostream>

template std::istream &std::istream::_M_extract<unsigned int>(unsigned int &);
template std::ostream &std::ostream::_M_insert<unsigned long>(unsigned long);
template std::ostream &std::__ostream_insert<char, std::char_traits<char> >(std::ostream &, const char *, std::streamsize);
