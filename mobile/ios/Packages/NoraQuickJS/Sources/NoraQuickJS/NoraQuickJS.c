#include "NoraQuickJS.h"
#include "quickjs.h"
#include <stdlib.h>
#include <string.h>
#include <time.h>

struct NoraQJS {
    JSRuntime *runtime;
    JSContext *context;
    NoraQJSHostCall callback;
    void *host;
    uint64_t deadline;
    bool timed_out;
};

static uint64_t monotonic_millis(void) {
    struct timespec now;
    clock_gettime(CLOCK_MONOTONIC, &now);
    return (uint64_t)now.tv_sec * 1000 + (uint64_t)now.tv_nsec / 1000000;
}

static int interrupt(JSRuntime *runtime, void *opaque) {
    (void)runtime;
    NoraQJS *vm = opaque;
    vm->timed_out = monotonic_millis() >= vm->deadline;
    return vm->timed_out;
}

static JSValue call_host(JSContext *context, JSValueConst this_value, int argc,
                         JSValueConst *argv) {
    (void)this_value;
    if (argc != 2 || !JS_IsString(argv[0]) || !JS_IsString(argv[1]))
        return JS_ThrowTypeError(context, "invalid host arguments");
    size_t operation_length, arguments_length;
    const char *operation = JS_ToCStringLen(context, &operation_length, argv[0]);
    const char *arguments = operation
        ? JS_ToCStringLen(context, &arguments_length, argv[1])
        : NULL;
    bool failed = false;
    char *result = NULL;
    if (operation && arguments && operation_length <= 64 &&
        arguments_length <= 2 * 1024 * 1024 &&
        !memchr(operation, 0, operation_length) &&
        !memchr(arguments, 0, arguments_length)) {
        NoraQJS *vm = JS_GetContextOpaque(context);
        result = vm->callback(vm->host, operation, arguments, &failed);
    } else {
        failed = true;
    }
    if (operation) JS_FreeCString(context, operation);
    if (arguments) JS_FreeCString(context, arguments);
    JSValue value = failed
        ? JS_ThrowTypeError(context, "LX host rejected the operation")
        : (result ? JS_NewString(context, result) : JS_UNDEFINED);
    free(result);
    return value;
}

NoraQJS *nora_qjs_create(void *host, NoraQJSHostCall callback) {
    NoraQJS *vm = calloc(1, sizeof(*vm));
    if (!vm) return NULL;
    vm->runtime = JS_NewRuntime();
    if (!vm->runtime) {
        nora_qjs_destroy(vm);
        return NULL;
    }
    JS_SetMemoryLimit(vm->runtime, 64 * 1024 * 1024);
    JS_SetMaxStackSize(vm->runtime, 1024 * 1024);
    JS_SetCanBlock(vm->runtime, false);
    JS_SetInterruptHandler(vm->runtime, interrupt, vm);
    // Context construction can execute built-in initialization.
    vm->deadline = monotonic_millis() + 1000;
    vm->context = JS_NewContext(vm->runtime);
    if (!vm->context) {
        nora_qjs_destroy(vm);
        return NULL;
    }
    vm->callback = callback;
    vm->host = host;
    JS_SetContextOpaque(vm->context, vm);
    JSValue global = JS_GetGlobalObject(vm->context);
    JSValue function = JS_NewCFunction(vm->context, call_host, "__noraHost", 2);
    int installed = JS_DefinePropertyValueStr(
        vm->context, global, "__noraHost", function, 0
    );
    JS_FreeValue(vm->context, global);
    if (installed < 0) {
        nora_qjs_destroy(vm);
        return NULL;
    }
    return vm;
}

void nora_qjs_destroy(NoraQJS *vm) {
    if (vm->context) JS_FreeContext(vm->context);
    if (vm->runtime) JS_FreeRuntime(vm->runtime);
    free(vm);
}

int nora_qjs_evaluate(NoraQJS *vm, const char *source, size_t length,
                      uint32_t budget_ms) {
    // A serial DispatchQueue can resume on a different worker thread.
    JS_UpdateStackTop(vm->runtime);
    vm->deadline = monotonic_millis() + budget_ms;
    vm->timed_out = false;
    JSValue result = JS_Eval(vm->context, source, length, "lx.js", JS_EVAL_TYPE_GLOBAL);
    bool failed = JS_IsException(result);
    JS_FreeValue(vm->context, result);
    if (failed) JS_FreeValue(vm->context, JS_GetException(vm->context));
    while (!failed && JS_IsJobPending(vm->runtime) && !interrupt(vm->runtime, vm)) {
        JSContext *job_context = NULL;
        if (JS_ExecutePendingJob(vm->runtime, &job_context) < 0) {
            JS_FreeValue(job_context, JS_GetException(job_context));
            failed = true;
        }
    }
    return vm->timed_out ? 2 : (failed ? 1 : 0);
}
