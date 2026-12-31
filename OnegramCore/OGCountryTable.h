#ifndef OGCountryTable_h
#define OGCountryTable_h

#include <stdbool.h>
#include <stdint.h>

typedef struct OGCountryTable OGCountryTable;

OGCountryTable *OGCountryTableCreate(const char *path, const char *country);
void OGCountryTableDestroy(OGCountryTable *table);
bool OGCountryTableContains(const OGCountryTable *table, uint32_t address);

#endif
