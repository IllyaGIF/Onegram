#ifndef TGCALLS_PROXY_H
#define TGCALLS_PROXY_H

#include <stdint.h>
#include <string>

namespace tgcalls {

struct Proxy {
	std::string host;
	uint16_t port = 0;
	std::string login;
	std::string password;
};

}

#endif
