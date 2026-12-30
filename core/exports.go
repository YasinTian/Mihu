package main

/*
#include <stdlib.h>
#include "bridge.h"
*/
import "C"
import "unsafe"

//export MihuCoreSetLogCallback
func MihuCoreSetLogCallback(cb C.core_log_cb) {
	if cb == nil {
		manager.setLogCallback(nil)
		return
	}
	manager.setLogCallback(func(level int, msg string) {
		cstr := C.CString(msg)
		C.call_core_log_cb(cb, C.int(level), cstr)
		C.free(unsafe.Pointer(cstr))
	})
}

//export MihuCoreInit
func MihuCoreInit(homeDir *C.char) *C.char {
	if err := manager.init(C.GoString(homeDir)); err != nil {
		return C.CString(errJSON(err))
	}
	return C.CString(okJSON())
}

//export MihuCoreValidateConfig
func MihuCoreValidateConfig(yamlText *C.char) *C.char {
	if err := manager.validateConfig(C.GoString(yamlText)); err != nil {
		return C.CString(errJSON(err))
	}
	return C.CString(okJSON())
}

//export MihuCoreStart
func MihuCoreStart(yamlText *C.char, tunFd C.int, mtu C.int, ipv4 *C.char, dnsAddr *C.char, cb C.protect_fd_cb) *C.char {
	var protectFn func(reqId int64, fd int)
	if cb != nil {
		protectFn = func(reqId int64, fd int) {
			C.call_protect_cb(cb, C.longlong(reqId), C.int(fd))
		}
	}
	err := manager.start(
		C.GoString(yamlText),
		int(tunFd),
		int(mtu),
		C.GoString(ipv4),
		C.GoString(dnsAddr),
		protectFn,
	)
	if err != nil {
		return C.CString(errJSON(err))
	}
	return C.CString(okJSON())
}

//export MihuCoreMarkProtected
func MihuCoreMarkProtected(reqId C.longlong) {
	manager.markProtected(int64(reqId))
}

//export MihuCoreStop
func MihuCoreStop() *C.char {
	manager.stop()
	return C.CString(okJSON())
}

//export MihuCoreReloadConfig
func MihuCoreReloadConfig(yamlText *C.char) *C.char {
	if err := manager.reloadConfig(C.GoString(yamlText)); err != nil {
		return C.CString(errJSON(err))
	}
	return C.CString(okJSON())
}

//export MihuCoreGetProxies
func MihuCoreGetProxies() *C.char {
	return C.CString(manager.getProxiesJSON())
}

//export MihuCoreParseProxies
func MihuCoreParseProxies(yamlText *C.char) *C.char {
	return C.CString(manager.parseProxiesFromYAML(C.GoString(yamlText)))
}

//export MihuCoreSelectProxy
func MihuCoreSelectProxy(groupName *C.char, proxyName *C.char) *C.char {
	if err := manager.selectProxy(C.GoString(groupName), C.GoString(proxyName)); err != nil {
		return C.CString(errJSON(err))
	}
	return C.CString(okJSON())
}

//export MihuCoreSetMode
func MihuCoreSetMode(mode *C.char) *C.char {
	if err := manager.setMode(C.GoString(mode)); err != nil {
		return C.CString(errJSON(err))
	}
	return C.CString(okJSON())
}

//export MihuCoreTestDelay
func MihuCoreTestDelay(proxyName *C.char, testUrl *C.char, timeoutMs C.int) *C.char {
	return C.CString(manager.testDelay(C.GoString(proxyName), C.GoString(testUrl), int(timeoutMs)))
}

//export MihuCoreTestOfflineDelay
func MihuCoreTestOfflineDelay(yamlText *C.char, proxyName *C.char, testUrl *C.char, timeoutMs C.int) *C.char {
	return C.CString(manager.testOfflineDelay(C.GoString(yamlText), C.GoString(proxyName), C.GoString(testUrl), int(timeoutMs)))
}

//export MihuCoreGetTraffic
func MihuCoreGetTraffic() *C.char {
	return C.CString(manager.getTrafficJSON())
}

//export MihuCoreGetConnections
func MihuCoreGetConnections() *C.char {
	return C.CString(manager.getConnectionsJSON())
}

//export MihuCoreCloseConnection
func MihuCoreCloseConnection(id *C.char) *C.char {
	if err := manager.closeConnection(C.GoString(id)); err != nil {
		return C.CString(errJSON(err))
	}
	return C.CString(okJSON())
}

//export MihuCoreCloseAllConnections
func MihuCoreCloseAllConnections() *C.char {
	manager.closeAllConnections()
	return C.CString(okJSON())
}

//export MihuCoreGetLogs
func MihuCoreGetLogs(limit C.int) *C.char {
	return C.CString(manager.getLogsJSON(int(limit)))
}

//export MihuCoreConvertLinks
func MihuCoreConvertLinks(rawText *C.char) *C.char {
	return C.CString(manager.convertLinksToYAML(C.GoString(rawText)))
}

//export MihuCoreVersion
func MihuCoreVersion() *C.char {
	return C.CString(manager.version())
}

//export MihuCoreForceGC
func MihuCoreForceGC() {
	manager.forceGC()
}

//export MihuCoreFreeString
func MihuCoreFreeString(ptr *C.char) {
	if ptr != nil {
		C.free(unsafe.Pointer(ptr))
	}
}

func main() {}
