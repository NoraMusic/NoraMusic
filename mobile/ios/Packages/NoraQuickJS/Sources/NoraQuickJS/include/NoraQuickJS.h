#ifndef NORA_QUICKJS_H
#define NORA_QUICKJS_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

typedef struct NoraQJS NoraQJS;

// Return a malloc-owned UTF-8 string or NULL for undefined.
typedef char *(*NoraQJSHostCall)(void *host, const char *operation,
                                const char *arguments, bool *failed);

NoraQJS *nora_qjs_create(void *host, NoraQJSHostCall callback);
void nora_qjs_destroy(NoraQJS *vm);
// Returns 0 on success, 1 for a JS exception, or 2 for an expired CPU budget.
int nora_qjs_evaluate(NoraQJS *vm, const char *source, size_t length,
                      uint32_t budget_ms);

#endif
