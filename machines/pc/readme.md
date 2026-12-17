# PC configuration

## Wake from suspend

[configuration.nix](./configuration.nix) configures these wake sources:

| Device | USB ID / interface | Wake behavior |
| --- | --- | --- |
| Razer Basilisk V3 X HyperSpeed mouse | `1532:00b9` | Disabled |
| Corsair K70 RGB MK.2 keyboard | `1b1c:1b49` | Enabled |
| Ethernet | `enp8s0` | Wake-on-LAN magic packets enabled |

The udev rules match physical USB devices rather than generic mouse or
keyboard interfaces. Both peripherals expose mouse and keyboard HID
interfaces, so a generic mouse rule could also disable keyboard wake.
The mouse rule disables wake for the entire Razer USB device.

The rules apply when each device is added or changed and has a
`power/wakeup` attribute. Update the vendor/product IDs if replacing either
peripheral. Shared receivers cannot independently control mouse and keyboard
wake through a single USB device's wake setting.

### Applying and testing

1. Rebuild the PC configuration using your normal NixOS rebuild workflow.
2. Reboot or reconnect both USB devices so their udev rules are applied.
3. Suspend the PC and check each wake source separately:
   - Mouse movement and clicks should not wake it.
   - A keyboard key should wake it.
   - A Wake-on-LAN magic packet sent to the Ethernet MAC address should wake it.

Firmware must allow USB keyboard and network wake. These settings target
suspend; wake from hibernation or shutdown also depends on hardware and firmware.

Nix evaluation and udev rule syntax validation passed when these changes
were added. Actual suspend/wake behavior has not been tested. Reading the
NIC's live Wake-on-LAN status was blocked by local privilege restrictions.
