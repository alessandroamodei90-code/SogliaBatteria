// SogliaBatteria.kext: battery charge thresholds of Huawei MateBooks, through the BIOS method \_SB.WMI1.WMAA
// (the WMI interface the Linux huawei-wmi driver uses too).
//
// Read:      ChargeStart / ChargeStop / LastResult properties in the I/O Registry.
// Commands:  IORegistryEntrySetCFProperties with {"Refresh": true} or {"ChargeStart": n, "ChargeStop": m}.
// At boot it only reads: it writes to the EC on request only, and reads back after every write.
#include <IOKit/IOService.h>
#include <IOKit/IOLib.h>
#include <IOKit/IOLocks.h>
#include <IOKit/acpi/IOACPIPlatformDevice.h>

#define LOG(fmt, ...) IOLog("SogliaBatteria: " fmt "\n", ##__VA_ARGS__)

static constexpr UInt8 kGroupBattery = 0x03, kSetThreshold = 0x10, kGetThreshold = 0x11;
static constexpr UInt32 kMinStop = 50, kMaxStop = 100, kMinStart = 40;

class SogliaBatteria : public IOService {
	OSDeclareDefaultStructors(SogliaBatteria)
public:
	IOService *probe(IOService *provider, SInt32 *score) override;
	bool start(IOService *provider) override;
	void free() override;
	IOReturn setProperties(OSObject *properties) override;
private:
	IOReturn call(UInt8 function, UInt8 a, UInt8 b, UInt8 out[3]);
	IOReturn refresh();
	IOReturn apply(UInt32 first, UInt32 last);
	IOACPIPlatformDevice *acpi = nullptr;
	IOLock *lock = nullptr;
};
OSDefineMetaClassAndStructors(SogliaBatteria, IOService)

IOService *SogliaBatteria::probe(IOService *provider, SInt32 *score) {
	auto dev = OSDynamicCast(IOACPIPlatformDevice, provider);
	if (!dev || !IOService::probe(provider, score)) return nullptr;
	// PNP0C14 is generic: only the Huawei device will do.
	auto uid = OSDynamicCast(OSString, dev->getProperty("_UID"));
	if (!uid || !uid->isEqualTo("HWMI") || dev->validateObject("WMAA") != kIOReturnSuccess) return nullptr;
	return this;
}

bool SogliaBatteria::start(IOService *provider) {
	if (!IOService::start(provider)) return false;
	acpi = OSDynamicCast(IOACPIPlatformDevice, provider);
	lock = IOLockAlloc();
	if (!acpi || !lock) return false;
	IOLockLock(lock);
	const IOReturn r = refresh();
	IOLockUnlock(lock);
	LOG("avvio, lettura soglie: 0x%x", r);
	registerService();
	return true;
}

void SogliaBatteria::free() {
	if (lock) { IOLockFree(lock); lock = nullptr; }
	IOService::free();
}

// WMAA(instance, method, buffer): byte 0 group, byte 1 function, bytes 2-3 arguments.
// Reply: Package { Buffer(4), Buffer(256) }; byte 0 of the second one is 0 on success.
IOReturn SogliaBatteria::call(UInt8 function, UInt8 a, UInt8 b, UInt8 out[3]) {
	const UInt8 request[8] = {kGroupBattery, function, a, b, 0, 0, 0, 0};
	OSObject *params[3] = {OSNumber::withNumber(0ULL, 32), OSNumber::withNumber(1ULL, 32),
	                       OSData::withBytes(request, sizeof(request))};
	OSObject *result = nullptr;
	IOReturn r = kIOReturnNoMemory;
	if (params[0] && params[1] && params[2]) r = acpi->evaluateObject("WMAA", &result, params, 3);
	for (auto &p : params) OSSafeReleaseNULL(p);
	if (r == kIOReturnSuccess) {
		OSData *data = OSDynamicCast(OSData, result);
		if (auto list = OSDynamicCast(OSArray, result)) data = OSDynamicCast(OSData, list->getObject(1));
		if (!data || data->getLength() < 3) r = kIOReturnUnderrun;
		else {
			memcpy(out, data->getBytesNoCopy(), 3);
			if (out[0] != 0) r = kIOReturnDeviceError;
		}
	}
	OSSafeReleaseNULL(result);
	return r;
}

IOReturn SogliaBatteria::refresh() {
	UInt8 out[3] = {};
	const IOReturn r = call(kGetThreshold, 0, 0, out);
	if (r == kIOReturnSuccess) {
		setProperty("ChargeStart", out[1], 32);
		setProperty("ChargeStop", out[2], 32);
	} else {
		removeProperty("ChargeStart");
		removeProperty("ChargeStop");
	}
	setProperty("LastResult", static_cast<UInt32>(r), 32);
	return r;
}

IOReturn SogliaBatteria::apply(UInt32 first, UInt32 last) {
	if (last < kMinStop || last > kMaxStop || first < kMinStart || first >= last) return kIOReturnBadArgument;
	UInt8 out[3] = {};
	IOReturn r = call(kSetThreshold, static_cast<UInt8>(first), static_cast<UInt8>(last), out);
	LOG("imposto %u-%u: 0x%x", first, last, r);
	IOSleep(200);   // give the EC time to store the values
	const IOReturn read = refresh();
	if (r == kIOReturnSuccess) r = read;
	if (r == kIOReturnSuccess) {
		auto s = OSDynamicCast(OSNumber, getProperty("ChargeStart")), e = OSDynamicCast(OSNumber, getProperty("ChargeStop"));
		if (!s || !e || s->unsigned32BitValue() != first || e->unsigned32BitValue() != last) r = kIOReturnNotWritable;
	}
	setProperty("LastResult", static_cast<UInt32>(r), 32);
	return r;
}

IOReturn SogliaBatteria::setProperties(OSObject *properties) {
	auto dict = OSDynamicCast(OSDictionary, properties);
	if (!dict || !lock) return kIOReturnBadArgument;
	auto s = OSDynamicCast(OSNumber, dict->getObject("ChargeStart"));
	auto e = OSDynamicCast(OSNumber, dict->getObject("ChargeStop"));
	IOReturn r = kIOReturnUnsupported;
	IOLockLock(lock);
	if (s && e) r = apply(s->unsigned32BitValue(), e->unsigned32BitValue());
	else if (dict->getObject("Refresh")) r = refresh();
	IOLockUnlock(lock);
	return r;
}
