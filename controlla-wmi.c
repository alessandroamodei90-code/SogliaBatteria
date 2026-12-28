// Reads everything SogliaBatteria.kext 1.1 offers, or sets one control. No root needed.
//   clang controlla-wmi.c -framework IOKit -framework CoreFoundation -o build/controlla-wmi
//   build/controlla-wmi                      read only
//   build/controlla-wmi FnLock 1             set one control, then read
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
static kern_return_t send(io_service_t s, const char *key, int value) {
    CFStringRef k = CFStringCreateWithCString(NULL, key, kCFStringEncodingUTF8); CFNumberRef v = CFNumberCreate(NULL, kCFNumberIntType, &value);
    CFDictionaryRef d = CFDictionaryCreate(NULL, (const void **)&k, (const void **)&v, 1, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    kern_return_t r = IORegistryEntrySetCFProperties(s, d); CFRelease(d); CFRelease(k); CFRelease(v); return r;
}
int main(int n, char **a) {
    io_service_t s = IOServiceGetMatchingService(0, IOServiceMatching("SogliaBatteria"));
    if (!s) { puts("kext not loaded"); return 1; }
    if (n == 3) {
        if (strcmp(a[1], "PerformanceMode") && strcmp(a[1], "FnLock")) { puts("unknown control"); return 1; }
        printf("%s = %s: 0x%x\n", a[1], a[2], send(s, a[1], atoi(a[2])));
    } else if (n != 1) { puts("usage: controlla-wmi [control value]"); return 1; }
    const char *cmd[] = {"Refresh", "ReadControls", "ReadFans", "ReadTemps"};
    for (int i = 0; i < 4; i++) printf("%-13s 0x%x\n", cmd[i], send(s, cmd[i], 1));
    const char *p[] = {"ChargeStart", "ChargeStop", "PerformanceMode", "FnLock", "Fan0RPM", "Fan1RPM", "TempBattery", "TempMemory", "TempCharger", "TempUSBC", "TempKeyboard", "TempAirOut"};
    for (unsigned i = 0; i < sizeof p / sizeof *p; i++) {
        CFStringRef k = CFStringCreateWithCString(NULL, p[i], kCFStringEncodingUTF8); CFTypeRef x = IORegistryEntryCreateCFProperty(s, k, NULL, 0); int v;
        if (x && CFNumberGetValue(x, kCFNumberIntType, &v)) printf("  %-16s %d\n", p[i], v); else printf("  %-16s -\n", p[i]);
    }
}
