#!/bin/bash
# After a reboot: is the kext loaded, and which thresholds does it read? Writes nothing.
kextstat 2>/dev/null | grep SogliaBatteria || echo "kext NOT loaded"
ioreg -rc SogliaBatteria -w0 | grep -E 'Charge|LastResult' || echo "no threshold read"
pmset -g rawbatt | tail -n +2
