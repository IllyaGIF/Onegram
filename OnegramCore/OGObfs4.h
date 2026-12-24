#ifndef OG_OBFS4_H
#define OG_OBFS4_H
#include <stdint.h>
void OGObfs4Forward(int client, int remote, const uint8_t cert[52], int iat);
int OGObfs4Probe(int remote, const uint8_t cert[52]);
#endif
