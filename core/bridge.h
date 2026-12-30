#ifndef MIHU_CORE_BRIDGE_H
#define MIHU_CORE_BRIDGE_H

#ifdef __cplusplus
extern "C" {
#endif

typedef void (*protect_fd_cb)(long long req_id, int fd);
typedef void (*core_log_cb)(int level, const char* msg);

static inline void call_protect_cb(protect_fd_cb cb, long long req_id, int fd) {
    if (cb != 0) {
        cb(req_id, fd);
    }
}

static inline void call_core_log_cb(core_log_cb cb, int level, const char* msg) {
    if (cb != 0) {
        cb(level, msg);
    }
}

#ifdef __cplusplus
}
#endif

#endif // MIHU_CORE_BRIDGE_H
