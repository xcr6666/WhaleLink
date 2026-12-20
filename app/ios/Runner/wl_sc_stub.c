#include <CoreFoundation/CoreFoundation.h>

// 新版 iOS Simulator SDK 的 SystemConfiguration 不再导出该旧常量，
// 但 RustDesk 的接口枚举仍引用它；提供一个同值常量避免模拟器链接失败。
__attribute__((visibility("default"))) const CFStringRef kSCNetworkInterfaceTypeIrDA = CFSTR("IrDA");
