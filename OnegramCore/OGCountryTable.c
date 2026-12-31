#include "OGCountryTable.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef struct {
    uint32_t first;
    uint32_t last;
} OGCountryRange;

struct OGCountryTable {
    OGCountryRange *ranges;
    size_t count;
    size_t capacity;
};

static int OGCompareRanges(const void *first, const void *second)
{
    uint32_t left = ((const OGCountryRange *)first)->first;
    uint32_t right = ((const OGCountryRange *)second)->first;
    return left < right ? -1 : left > right;
}

static bool OGCountryTableAppend(OGCountryTable *table, uint32_t first, uint32_t last)
{
    if (table->count != 0 && table->ranges[table->count - 1].last != UINT32_MAX && table->ranges[table->count - 1].last + 1 == first)
    {
        table->ranges[table->count - 1].last = last;
        return true;
    }
    if (table->count == table->capacity)
    {
        size_t capacity = table->capacity == 0 ? 4096 : table->capacity * 2;
        OGCountryRange *ranges = realloc(table->ranges, capacity * sizeof(*ranges));
        if (ranges == NULL)
            return false;
        table->ranges = ranges;
        table->capacity = capacity;
    }
    table->ranges[table->count].first = first;
    table->ranges[table->count++].last = last;
    return true;
}

OGCountryTable *OGCountryTableCreate(const char *path, const char *country)
{
    FILE *file = fopen(path, "r");
    OGCountryTable *table = file == NULL ? NULL : calloc(1, sizeof(*table));
    char line[128];
    while (table != NULL && fgets(line, sizeof(line), file) != NULL)
    {
        char *separator = strrchr(line, ',');
        if (line[0] == '#' || separator == NULL || strncmp(separator + 1, country, 2) != 0)
            continue;
        char *end = NULL;
        unsigned long first = strtoul(line, &end, 10);
        if (*end != ',')
            continue;
        unsigned long last = strtoul(end + 1, NULL, 10);
        if (last >= first && !OGCountryTableAppend(table, (uint32_t)first, (uint32_t)last))
        {
            OGCountryTableDestroy(table);
            table = NULL;
        }
    }
    if (file != NULL)
        fclose(file);
    if (table != NULL)
        qsort(table->ranges, table->count, sizeof(*table->ranges), OGCompareRanges);
    return table;
}

void OGCountryTableDestroy(OGCountryTable *table)
{
    if (table == NULL)
        return;
    free(table->ranges);
    free(table);
}

bool OGCountryTableContains(const OGCountryTable *table, uint32_t address)
{
    size_t low = 0;
    size_t high = table == NULL ? 0 : table->count;
    while (low < high)
    {
        size_t middle = low + (high - low) / 2;
        if (address < table->ranges[middle].first)
            high = middle;
        else if (address > table->ranges[middle].last)
            low = middle + 1;
        else
            return true;
    }
    return false;
}
