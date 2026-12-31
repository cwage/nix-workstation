# Kinesis Freestyle Pro external keyboard. Opt-in: import on hosts it gets
# plugged into.
#
# Evdev-level key remaps, the same approach as the per-host internal-keyboard
# hwdb entries, so the external keyboard behaves like the laptop's own:
#   CapsLock -> Left Control (one-way; left Ctrl stays Ctrl)
#   Grave    -> Escape       (the key above Tab sends Esc)
#   Escape   -> Grave        (physical Esc sends `/~)
# plus one remap the laptop keyboard doesn't need:
#   Left Win -> Left Alt     (it sits right beside Left Alt and gets hit by
#                             accident; this leaves the keyboard with no
#                             Super key)
# Scancodes are USB HID usages: 70039=CapsLock 70035=Grave 70029=Escape
# 700e3=Left GUI (Win).
#
# The match is the USB vendor:product pair 29ea:0102, taken from
# /sys/class/input/eventN/device/modalias. The Freestyle Pro identifies itself
# as "Kinesis Freestyle Edge Keyboard". udev applies the entry each time the
# keyboard is plugged in, so hotplug needs nothing else.
#
# NOTE: don't also remap these keys in the keyboard's onboard programming or
# at the XKB layer, or the layers cancel out.

{ ... }:

{
  services.udev.extraHwdb = ''
    evdev:input:b0003v29EAp0102*
     KEYBOARD_KEY_70039=leftctrl
     KEYBOARD_KEY_70029=grave
     KEYBOARD_KEY_70035=esc
     KEYBOARD_KEY_700e3=leftalt
  '';
}
