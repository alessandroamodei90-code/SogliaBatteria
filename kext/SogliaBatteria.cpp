// SogliaBatteria.kext: battery charge thresholds of Huawei MateBooks, through the BIOS method \_SB.WMI1.WMAA
// (the WMI interface the Linux huawei-wmi driver uses too).
//
// Read:      ChargeStart / ChargeStop / LastResult properties in the I/O Registry.
//            Fan0RPM / Fan1RPM after a "ReadFans" command, the Temp... values after "ReadTemps",
//            PerformanceMode and FnLock (0 or 1) after "ReadControls".
// Commands:  IORegistryEntrySetCFProperties with {"Refresh": true}, {"ReadFans": true}, {"ReadTemps": true},
//            {"ReadControls": true}, {"<control>": value} or {"ChargeStart": n, "ChargeStop": m}.
// At boot it only reads: it writes to the EC on request only, and reads back after every write.
#include <IOKit/IOService.h>
#include <IOKit/IOLib.h>
#include <IOKit/IOLocks.h>
#include <IOKit/acpi/IOACPIPlatformDevice.h>

#define LOG(fmt, ...) IOLog("SogliaBatteria: " fmt "\n", ##__VA_ARGS__)

static constexpr UInt8 kGroupBattery = 0x03, kSetThreshold = 0x10, kGetThreshold = 0x11;
static constexpr UInt8 kGroupSensors = 0x02, kGetFanSpeed = 0x08;   // SSDT GFNS -> EC command 0x027C, read only
static constexpr UInt8 kGetTemp = 0x02;                             // GTMP -> EC 0x0261, read only
static constexpr UInt64 kTempIntervalNs = 4000000000ULL;

// Settings that are read back after every write. reply/argument: what the BIOS answers and wants for values 0 and 1.
struct Control {
	const char *name;
	UInt8 group, get, set, byte, values;
	UInt8 reply[2], raw[2], argument[2];   // raw: the controller's own code, if the BIOS does not translate it
};
static const Control kControls[] = {
	{"PerformanceMode", 0x04, 0x0E, 0x0F, 1, 2, {0, 1}, {0, 0}, {0, 1}},                   // Fn+P: GTUB / STUB -> EC 0x027B / 0x027A
	{"FnLock",          0x04, 0x06, 0x07, 1, 2, {1, 2}, {0x55, 0x5A}, {1, 2}},             // GFRS / SFRS -> EC 0x026B / 0x026C
};

// Sensor numbers and meanings from the BIOS itself (SSDT1, devices SEN2-SENP).
static const struct {const char *name; UInt8 sensor;} kTemps[] = {
	{"TempBattery", 0x0E}, {"TempMemory", 0x0B}, {"TempCharger", 0x08},
	{"TempUSBC", 0x07}, {"TempKeyboard", 0x23}, {"TempAirOut", 0x2A},
};
static constexpr UInt32 kFans = 2, kMaxRPM = 10000;
static constexpr UInt64 kFanIntervalNs = 1500000000ULL;             // each EC command takes 10 ms or more
static constexpr UInt32 kMinStop = 50, kMaxStop = 100, kMinStart = 40;

class SogliaBatteria : public IOService {
	OSDeclareDefaultStructors(SogliaBatteria)
public:
	IOService *probe(IOService *provider, SInt32 *score) override;
	bool start(IOService *provider) override;
	void free() override;
	IOReturn setProperties(OSObject *properties) override;
private:
	IOReturn call(UInt8 group, UInt8 function, UInt8 a, UInt8 b, UInt8 out[3]);
	IOReturn refresh();
	IOReturn readFans();
	IOReturn readTemps();
	IOReturn readControl(const Control &c);
	IOReturn applyControl(const Control &c, UInt32 value);
	IOReturn apply(UInt32 first, UInt32 last);
	IOACPIPlatformDevice *acpi = nullptr;
	IOLock *lock = nullptr;
	UInt64 lastFanRead = 0, lastTempRead = 0;
	IOReturn lastTempResult = kIOReturnNotReady;
	IOReturn lastFanResult = kIOReturnNotReady;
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
IOReturn SogliaBatteria::call(UInt8 group, UInt8 function, UInt8 a, UInt8 b, UInt8 out[3]) {
	const UInt8 request[8] = {group, function, a, b, 0, 0, 0, 0};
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
	const IOReturn r = call(kGroupBattery, kGetThreshold, 0, 0, out);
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

// Reply: byte 0 status, bytes 1-2 speed in rpm, low byte first. Never called at boot or on a timer.
IOReturn SogliaBatteria::readFans() {
	UInt64 now = 0;
	clock_get_uptime(&now);
	absolutetime_to_nanoseconds(now, &now);
	if (lastFanRead && now - lastFanRead < kFanIntervalNs) return lastFanResult;   // keep the last values
	static const char *const names[kFans] = {"Fan0RPM", "Fan1RPM"};
	for (UInt32 i = 0; i < kFans; i++) {
		UInt8 out[3] = {};
		IOReturn r = i && lastFanResult != kIOReturnSuccess ? lastFanResult
		                                                   : call(kGroupSensors, kGetFanSpeed, static_cast<UInt8>(i), 0, out);
		const UInt32 rpm = out[1] | static_cast<UInt32>(out[2]) << 8;
		if (r == kIOReturnSuccess && rpm > kMaxRPM) r = kIOReturnInvalid;
		if (r == kIOReturnSuccess) setProperty(names[i], rpm, 32);
		else removeProperty(names[i]);
		if (i == 0) lastFanResult = r;   // the second fan may not exist
	}
	clock_get_uptime(&now);
	absolutetime_to_nanoseconds(now, &lastFanRead);
	return lastFanResult;
}

IOReturn SogliaBatteria::readControl(const Control &c) {
	UInt8 out[3] = {};
	IOReturn r = call(c.group, c.get, 0, 0, out);
	if (r == kIOReturnSuccess) {
		r = kIOReturnInvalid;   // an answer we do not know hides the control
		for (UInt32 v = 0; v < c.values; v++)
			if (out[c.byte] == c.reply[v] || (c.raw[v] && out[c.byte] == c.raw[v])) { setProperty(c.name, v, 32); r = kIOReturnSuccess; }
	}
	if (r != kIOReturnSuccess) removeProperty(c.name);
	return r;
}

IOReturn SogliaBatteria::applyControl(const Control &c, UInt32 value) {
	if (value >= c.values) return kIOReturnBadArgument;
	IOReturn r = readControl(c);          // do not write what cannot be read
	if (r != kIOReturnSuccess) return r;
	UInt8 out[3] = {};
	r = call(c.group, c.set, c.argument[value], 0, out);
	LOG("%s = %u: 0x%x", c.name, value, r);
	IOSleep(200);
	const IOReturn read = readControl(c);
	if (r == kIOReturnSuccess) r = read;
	if (r == kIOReturnSuccess) {
		auto n = OSDynamicCast(OSNumber, getProperty(c.name));
		if (!n || n->unsigned32BitValue() != value) r = kIOReturnNotWritable;   // the controller can refuse
	}
	return r;
}

// Reply: byte 0 status, byte 1 sign, byte 2 whole degrees.
IOReturn SogliaBatteria::readTemps() {
	UInt64 now = 0;
	clock_get_uptime(&now);
	absolutetime_to_nanoseconds(now, &now);
	if (lastTempRead && now - lastTempRead < kTempIntervalNs) return lastTempResult;
	lastTempResult = kIOReturnNotReady;
	for (auto &t : kTemps) {
		UInt8 out[3] = {};
		const IOReturn r = call(kGroupSensors, kGetTemp, t.sensor, 0, out);
		if (r == kIOReturnSuccess && !out[1] && out[2] > 0 && out[2] < 120) {
			setProperty(t.name, out[2], 32);
			lastTempResult = kIOReturnSuccess;
		} else removeProperty(t.name);
		if (r == kIOReturnTimeout || r == kIOReturnDeviceError) break;   // do not queue behind a stuck controller
	}
	clock_get_uptime(&now);
	absolutetime_to_nanoseconds(now, &lastTempRead);
	return lastTempResult;
}

IOReturn SogliaBatteria::apply(UInt32 first, UInt32 last) {
	if (last < kMinStop || last > kMaxStop || first < kMinStart || first >= last) return kIOReturnBadArgument;
	UInt8 out[3] = {};
	IOReturn r = call(kGroupBattery, kSetThreshold, static_cast<UInt8>(first), static_cast<UInt8>(last), out);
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
	else if (dict->getObject("ReadFans")) r = readFans();
	else if (dict->getObject("ReadTemps")) r = readTemps();
	else if (dict->getObject("ReadControls")) {
		for (auto &c : kControls) if (readControl(c) == kIOReturnSuccess) r = kIOReturnSuccess;
	} else {
		for (auto &c : kControls)
			if (auto n = OSDynamicCast(OSNumber, dict->getObject(c.name))) { r = applyControl(c, n->unsigned32BitValue()); break; }
	}
	IOLockUnlock(lock);
	return r;
}
