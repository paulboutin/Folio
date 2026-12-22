#pragma once
#include <stddef.h>
#include <stdint.h>

// Input is borrowed UTF-8. Output is owned JSON with UTF-16 offsets.
char *folio_check(const uint8_t *bytes, size_t length);
void folio_free(char *result);
