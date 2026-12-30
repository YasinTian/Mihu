#include "napi/native_api.h"
#include "hilog/log.h"
#include "include/bridge.h"
#include "include/libmihomo_core.h"

#include <mutex>
#include <string>
#include <cstring>

namespace {

constexpr unsigned int LOG_DOMAIN_ID = 0xFF00;
constexpr const char* LOG_TAG_STR = "MihuNapi";

std::mutex g_tsfnMutex;
napi_threadsafe_function g_protectTsfn = nullptr;

struct ProtectEvent {
    long long reqId;
    int fd;
};

std::string GetStringArg(napi_env env, napi_value val) {
    size_t len = 0;
    napi_get_value_string_utf8(env, val, nullptr, 0, &len);
    std::string out(len, '\0');
    if (len > 0) {
        napi_get_value_string_utf8(env, val, &out[0], len + 1, &len);
    }
    return out;
}

napi_value CreateAndFreeGoString(napi_env env, char* goStr) {
    if (goStr == nullptr) {
        napi_value empty;
        napi_create_string_utf8(env, "", 0, &empty);
        return empty;
    }
    napi_value result;
    napi_create_string_utf8(env, goStr, std::strlen(goStr), &result);
    MihuCoreFreeString(goStr);
    return result;
}

void ProtectCallJs(napi_env env, napi_value jsCallback, void* /*context*/, void* data) {
    ProtectEvent* ev = static_cast<ProtectEvent*>(data);
    if (ev == nullptr) {
        return;
    }
    if (env != nullptr && jsCallback != nullptr) {
        napi_value args[2];
        napi_create_int64(env, static_cast<int64_t>(ev->reqId), &args[0]);
        napi_create_int32(env, static_cast<int32_t>(ev->fd), &args[1]);
        napi_call_function(env, nullptr, jsCallback, 2, args, nullptr);
    }
    delete ev;
}

void OnProtectFd(long long reqId, int fd) {
    std::lock_guard<std::mutex> lock(g_tsfnMutex);
    if (g_protectTsfn == nullptr) {
        OH_LOG_WARN(LOG_APP, "Protect callback called with null tsfn reqId=%{public}lld fd=%{public}d", reqId, fd);
        return;
    }
    ProtectEvent* ev = new ProtectEvent{reqId, fd};
    napi_status st = napi_call_threadsafe_function(g_protectTsfn, ev, napi_tsfn_nonblocking);
    if (st != napi_ok) {
        delete ev;
        OH_LOG_ERROR(LOG_APP, "napi_call_threadsafe_function failed status=%{public}d", static_cast<int>(st));
    }
}

void OnCoreLog(int level, const char* msg) {
    if (msg == nullptr) {
        return;
    }
    LogLevel hilogLevel = LOG_INFO;
    if (level == 2) {
        hilogLevel = LOG_WARN;
    } else if (level >= 3) {
        hilogLevel = LOG_ERROR;
    } else if (level == 0) {
        hilogLevel = LOG_DEBUG;
    }
    OH_LOG_Print(LOG_APP, hilogLevel, LOG_DOMAIN_ID, "MihomoCore", "%{public}s", msg);
}

napi_value NapiInitCore(napi_env env, napi_callback_info info) {
    MihuCoreSetLogCallback(OnCoreLog);
    size_t argc = 1;
    napi_value args[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    std::string homeDir = (argc >= 1) ? GetStringArg(env, args[0]) : "";
    char* res = MihuCoreInit(const_cast<char*>(homeDir.c_str()));
    return CreateAndFreeGoString(env, res);
}

napi_value NapiValidateConfig(napi_env env, napi_callback_info info) {
    size_t argc = 1;
    napi_value args[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    std::string yamlText = (argc >= 1) ? GetStringArg(env, args[0]) : "";
    char* res = MihuCoreValidateConfig(const_cast<char*>(yamlText.c_str()));
    return CreateAndFreeGoString(env, res);
}

struct StartCoreWorkData {
    napi_async_work work = nullptr;
    napi_deferred deferred = nullptr;
    std::string yamlText;
    int32_t tunFd = 0;
    int32_t mtu = 1400;
    std::string ipv4;
    std::string dnsAddr;
    protect_fd_cb cb = nullptr;
    std::string resultJson;
};

void ExecuteStartCoreWork(napi_env /*env*/, void* data) {
    StartCoreWorkData* wd = static_cast<StartCoreWorkData*>(data);
    char* res = MihuCoreStart(
        const_cast<char*>(wd->yamlText.c_str()),
        static_cast<int>(wd->tunFd),
        static_cast<int>(wd->mtu),
        const_cast<char*>(wd->ipv4.c_str()),
        const_cast<char*>(wd->dnsAddr.c_str()),
        wd->cb
    );
    if (res != nullptr) {
        wd->resultJson = res;
        MihuCoreFreeString(res);
    } else {
        wd->resultJson = "{\"ok\":false,\"error\":\"null response\"}";
    }
}

void CompleteStartCoreWork(napi_env env, napi_status /*status*/, void* data) {
    StartCoreWorkData* wd = static_cast<StartCoreWorkData*>(data);
    napi_value resultVal;
    napi_create_string_utf8(env, wd->resultJson.c_str(), wd->resultJson.size(), &resultVal);
    napi_resolve_deferred(env, wd->deferred, resultVal);
    napi_delete_async_work(env, wd->work);
    delete wd;
}

napi_value NapiStartCore(napi_env env, napi_callback_info info) {
    size_t argc = 6;
    napi_value args[6] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);

    StartCoreWorkData* wd = new StartCoreWorkData();
    wd->yamlText = (argc >= 1) ? GetStringArg(env, args[0]) : "";
    if (argc >= 2) {
        napi_get_value_int32(env, args[1], &wd->tunFd);
    }
    if (argc >= 3) {
        napi_get_value_int32(env, args[2], &wd->mtu);
    } else {
        wd->mtu = 1400;
    }
    wd->ipv4 = (argc >= 4) ? GetStringArg(env, args[3]) : "172.19.0.1/30";
    wd->dnsAddr = (argc >= 5) ? GetStringArg(env, args[4]) : "172.19.0.2";

    if (argc >= 6) {
        napi_valuetype cbType = napi_undefined;
        napi_typeof(env, args[5], &cbType);
        if (cbType == napi_function) {
            std::lock_guard<std::mutex> lock(g_tsfnMutex);
            if (g_protectTsfn != nullptr) {
                napi_release_threadsafe_function(g_protectTsfn, napi_tsfn_abort);
                g_protectTsfn = nullptr;
            }
            napi_value resourceName;
            napi_create_string_utf8(env, "MihuProtectFd", NAPI_AUTO_LENGTH, &resourceName);
            napi_create_threadsafe_function(
                env, args[5], nullptr, resourceName, 0, 1, nullptr, nullptr, nullptr, ProtectCallJs, &g_protectTsfn
            );
            wd->cb = OnProtectFd;
        }
    }

    napi_value promise;
    napi_create_promise(env, &wd->deferred, &promise);

    napi_value workName;
    napi_create_string_utf8(env, "MihuStartCore", NAPI_AUTO_LENGTH, &workName);
    napi_create_async_work(env, nullptr, workName, ExecuteStartCoreWork, CompleteStartCoreWork, wd, &wd->work);
    napi_queue_async_work(env, wd->work);
    return promise;
}

napi_value NapiMarkProtected(napi_env env, napi_callback_info info) {
    size_t argc = 1;
    napi_value args[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    int64_t reqId = 0;
    if (argc >= 1) {
        napi_get_value_int64(env, args[0], &reqId);
    }
    MihuCoreMarkProtected(static_cast<long long>(reqId));
    napi_value undef;
    napi_get_undefined(env, &undef);
    return undef;
}

napi_value NapiStopCore(napi_env env, napi_callback_info /*info*/) {
    char* res = MihuCoreStop();
    {
        std::lock_guard<std::mutex> lock(g_tsfnMutex);
        if (g_protectTsfn != nullptr) {
            napi_release_threadsafe_function(g_protectTsfn, napi_tsfn_release);
            g_protectTsfn = nullptr;
        }
    }
    return CreateAndFreeGoString(env, res);
}

struct ReloadWorkData {
    napi_async_work work = nullptr;
    napi_deferred deferred = nullptr;
    std::string yamlText;
    std::string resultJson;
};

void ExecuteReloadWork(napi_env /*env*/, void* data) {
    ReloadWorkData* wd = static_cast<ReloadWorkData*>(data);
    char* res = MihuCoreReloadConfig(const_cast<char*>(wd->yamlText.c_str()));
    if (res != nullptr) {
        wd->resultJson = res;
        MihuCoreFreeString(res);
    } else {
        wd->resultJson = "{\"ok\":false,\"error\":\"null response\"}";
    }
}

void CompleteReloadWork(napi_env env, napi_status /*status*/, void* data) {
    ReloadWorkData* wd = static_cast<ReloadWorkData*>(data);
    napi_value resultVal;
    napi_create_string_utf8(env, wd->resultJson.c_str(), wd->resultJson.size(), &resultVal);
    napi_resolve_deferred(env, wd->deferred, resultVal);
    napi_delete_async_work(env, wd->work);
    delete wd;
}

napi_value NapiReloadConfig(napi_env env, napi_callback_info info) {
    size_t argc = 1;
    napi_value args[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);

    ReloadWorkData* wd = new ReloadWorkData();
    wd->yamlText = (argc >= 1) ? GetStringArg(env, args[0]) : "";

    napi_value promise;
    napi_create_promise(env, &wd->deferred, &promise);

    napi_value workName;
    napi_create_string_utf8(env, "MihuReloadConfig", NAPI_AUTO_LENGTH, &workName);
    napi_create_async_work(env, nullptr, workName, ExecuteReloadWork, CompleteReloadWork, wd, &wd->work);
    napi_queue_async_work(env, wd->work);
    return promise;
}

napi_value NapiGetProxies(napi_env env, napi_callback_info /*info*/) {
    return CreateAndFreeGoString(env, MihuCoreGetProxies());
}

napi_value NapiParseProxies(napi_env env, napi_callback_info info) {
    size_t argc = 1;
    napi_value args[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    std::string yamlText = (argc >= 1) ? GetStringArg(env, args[0]) : "";
    return CreateAndFreeGoString(env, MihuCoreParseProxies(const_cast<char*>(yamlText.c_str())));
}

napi_value NapiSelectProxy(napi_env env, napi_callback_info info) {
    size_t argc = 2;
    napi_value args[2] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    std::string group = (argc >= 1) ? GetStringArg(env, args[0]) : "";
    std::string proxy = (argc >= 2) ? GetStringArg(env, args[1]) : "";
    char* res = MihuCoreSelectProxy(const_cast<char*>(group.c_str()), const_cast<char*>(proxy.c_str()));
    return CreateAndFreeGoString(env, res);
}

napi_value NapiSetMode(napi_env env, napi_callback_info info) {
    size_t argc = 1;
    napi_value args[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    std::string mode = (argc >= 1) ? GetStringArg(env, args[0]) : "rule";
    char* res = MihuCoreSetMode(const_cast<char*>(mode.c_str()));
    return CreateAndFreeGoString(env, res);
}

struct DelayWorkData {
    napi_async_work work = nullptr;
    napi_deferred deferred = nullptr;
    std::string proxyName;
    std::string testUrl;
    int32_t timeoutMs = 5000;
    std::string resultJson;
};

void ExecuteDelayWork(napi_env /*env*/, void* data) {
    DelayWorkData* wd = static_cast<DelayWorkData*>(data);
    char* res = MihuCoreTestDelay(
        const_cast<char*>(wd->proxyName.c_str()),
        const_cast<char*>(wd->testUrl.c_str()),
        static_cast<int>(wd->timeoutMs)
    );
    if (res != nullptr) {
        wd->resultJson = res;
        MihuCoreFreeString(res);
    } else {
        wd->resultJson = "{\"ok\":false,\"error\":\"null response\"}";
    }
}

void CompleteDelayWork(napi_env env, napi_status /*status*/, void* data) {
    DelayWorkData* wd = static_cast<DelayWorkData*>(data);
    napi_value resultVal;
    napi_create_string_utf8(env, wd->resultJson.c_str(), wd->resultJson.size(), &resultVal);
    napi_resolve_deferred(env, wd->deferred, resultVal);
    napi_delete_async_work(env, wd->work);
    delete wd;
}

napi_value NapiTestDelay(napi_env env, napi_callback_info info) {
    size_t argc = 3;
    napi_value args[3] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);

    DelayWorkData* wd = new DelayWorkData();
    wd->proxyName = (argc >= 1) ? GetStringArg(env, args[0]) : "";
    wd->testUrl = (argc >= 2) ? GetStringArg(env, args[1]) : "https://www.gstatic.com/generate_204";
    if (argc >= 3) {
        napi_get_value_int32(env, args[2], &wd->timeoutMs);
    }

    napi_value promise;
    napi_create_promise(env, &wd->deferred, &promise);

    napi_value workName;
    napi_create_string_utf8(env, "MihuTestDelay", NAPI_AUTO_LENGTH, &workName);
    napi_create_async_work(env, nullptr, workName, ExecuteDelayWork, CompleteDelayWork, wd, &wd->work);
    napi_queue_async_work(env, wd->work);
    return promise;
}

struct OfflineDelayWorkData {
    napi_async_work work = nullptr;
    napi_deferred deferred = nullptr;
    std::string yamlText;
    std::string proxyName;
    std::string testUrl;
    int32_t timeoutMs = 5000;
    std::string resultJson;
};

void ExecuteOfflineDelayWork(napi_env /*env*/, void* data) {
    OfflineDelayWorkData* wd = static_cast<OfflineDelayWorkData*>(data);
    char* res = MihuCoreTestOfflineDelay(
        const_cast<char*>(wd->yamlText.c_str()),
        const_cast<char*>(wd->proxyName.c_str()),
        const_cast<char*>(wd->testUrl.c_str()),
        static_cast<int>(wd->timeoutMs)
    );
    if (res != nullptr) {
        wd->resultJson = res;
        MihuCoreFreeString(res);
    } else {
        wd->resultJson = "{\"ok\":false,\"error\":\"null response\"}";
    }
}

void CompleteOfflineDelayWork(napi_env env, napi_status /*status*/, void* data) {
    OfflineDelayWorkData* wd = static_cast<OfflineDelayWorkData*>(data);
    napi_value resultVal;
    napi_create_string_utf8(env, wd->resultJson.c_str(), wd->resultJson.size(), &resultVal);
    napi_resolve_deferred(env, wd->deferred, resultVal);
    napi_delete_async_work(env, wd->work);
    delete wd;
}

napi_value NapiTestOfflineDelay(napi_env env, napi_callback_info info) {
    size_t argc = 4;
    napi_value args[4] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);

    OfflineDelayWorkData* wd = new OfflineDelayWorkData();
    wd->yamlText = (argc >= 1) ? GetStringArg(env, args[0]) : "";
    wd->proxyName = (argc >= 2) ? GetStringArg(env, args[1]) : "";
    wd->testUrl = (argc >= 3) ? GetStringArg(env, args[2]) : "https://www.gstatic.com/generate_204";
    if (argc >= 4) {
        napi_get_value_int32(env, args[3], &wd->timeoutMs);
    }

    napi_value promise;
    napi_create_promise(env, &wd->deferred, &promise);

    napi_value workName;
    napi_create_string_utf8(env, "MihuTestOfflineDelay", NAPI_AUTO_LENGTH, &workName);
    napi_create_async_work(env, nullptr, workName, ExecuteOfflineDelayWork, CompleteOfflineDelayWork, wd, &wd->work);
    napi_queue_async_work(env, wd->work);
    return promise;
}

napi_value NapiGetTraffic(napi_env env, napi_callback_info /*info*/) {
    return CreateAndFreeGoString(env, MihuCoreGetTraffic());
}

napi_value NapiGetConnections(napi_env env, napi_callback_info /*info*/) {
    return CreateAndFreeGoString(env, MihuCoreGetConnections());
}

napi_value NapiCloseConnection(napi_env env, napi_callback_info info) {
    size_t argc = 1;
    napi_value args[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    std::string id = (argc >= 1) ? GetStringArg(env, args[0]) : "";
    return CreateAndFreeGoString(env, MihuCoreCloseConnection(const_cast<char*>(id.c_str())));
}

napi_value NapiCloseAllConnections(napi_env env, napi_callback_info /*info*/) {
    return CreateAndFreeGoString(env, MihuCoreCloseAllConnections());
}

napi_value NapiGetLogs(napi_env env, napi_callback_info info) {
    size_t argc = 1;
    napi_value args[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    int32_t limit = 100;
    if (argc >= 1) {
        napi_get_value_int32(env, args[0], &limit);
    }
    return CreateAndFreeGoString(env, MihuCoreGetLogs(static_cast<int>(limit)));
}

napi_value NapiConvertLinks(napi_env env, napi_callback_info info) {
    size_t argc = 1;
    napi_value args[1] = {nullptr};
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    std::string rawText = (argc >= 1) ? GetStringArg(env, args[0]) : "";
    return CreateAndFreeGoString(env, MihuCoreConvertLinks(const_cast<char*>(rawText.c_str())));
}

napi_value NapiGetVersion(napi_env env, napi_callback_info /*info*/) {
    return CreateAndFreeGoString(env, MihuCoreVersion());
}

napi_value NapiForceGC(napi_env env, napi_callback_info /*info*/) {
    MihuCoreForceGC();
    napi_value undef;
    napi_get_undefined(env, &undef);
    return undef;
}

} // namespace

EXTERN_C_START
static napi_value Init(napi_env env, napi_value exports) {
    MihuCoreSetLogCallback(OnCoreLog);
    napi_property_descriptor desc[] = {
        { "initCore", nullptr, NapiInitCore, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "validateConfig", nullptr, NapiValidateConfig, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "startCore", nullptr, NapiStartCore, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "markProtected", nullptr, NapiMarkProtected, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "stopCore", nullptr, NapiStopCore, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "reloadConfig", nullptr, NapiReloadConfig, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "getProxies", nullptr, NapiGetProxies, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "parseProxies", nullptr, NapiParseProxies, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "selectProxy", nullptr, NapiSelectProxy, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "setMode", nullptr, NapiSetMode, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "testDelay", nullptr, NapiTestDelay, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "testOfflineDelay", nullptr, NapiTestOfflineDelay, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "getTraffic", nullptr, NapiGetTraffic, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "getConnections", nullptr, NapiGetConnections, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "closeConnection", nullptr, NapiCloseConnection, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "closeAllConnections", nullptr, NapiCloseAllConnections, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "getLogs", nullptr, NapiGetLogs, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "convertLinks", nullptr, NapiConvertLinks, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "getVersion", nullptr, NapiGetVersion, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "forceGC", nullptr, NapiForceGC, nullptr, nullptr, nullptr, napi_default, nullptr }
    };
    napi_define_properties(env, exports, sizeof(desc) / sizeof(desc[0]), desc);
    return exports;
}
EXTERN_C_END

static napi_module mihuNapiModule = {
    .nm_version = 1,
    .nm_flags = 0,
    .nm_filename = nullptr,
    .nm_register_func = Init,
    .nm_modname = "mihu_napi",
    .nm_priv = nullptr,
    .reserved = { 0 }
};

extern "C" __attribute__((constructor)) void RegisterMihuNapiModule(void) {
    napi_module_register(&mihuNapiModule);
}
