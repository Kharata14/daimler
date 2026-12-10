#!/bin/bash
# Your phone's camera and microphone on this computer (scrcpy over wireless debugging).
#   phonecam.sh status              -> {"deps","device","cam","mic"}
#   phonecam.sh install             scrcpy + android-tools (asks for your password)
#   phonecam.sh pair <ip:port> <code>   pair once (phone: Developer options › Wireless debugging › Pair with code)
#   phonecam.sh cam [front|back]    runs until stopped: the camera appears as "Phone camera" in video apps
#   phonecam.sh mic                 runs until stopped: "Phone microphone" appears as a mic
VID=/dev/video42
running() { for p in $(pgrep -x scrcpy); do tr '\0' ' ' < /proc/$p/cmdline; echo; done | grep -q -- "$1"; }
have() { command -v scrcpy >/dev/null && command -v adb >/dev/null; }
device() {
  adb devices 2>/dev/null | awk 'NR>1 && $2=="device" {print $1; exit}'
}
connect() {   # find the phone's wireless debugging on the network and connect
  [ -n "$(device)" ] && return 0
  adb mdns services 2>/dev/null | awk '/_adb-tls-connect/ {print $NF}' | while read -r a; do adb connect "$a" >/dev/null 2>&1; done
  sleep 1; [ -n "$(device)" ]
}
case "$1" in
  status)
    d=""; have && d=$(device)
    printf '{"deps": %s, "device": "%s", "cam": %s, "mic": %s}\n' "$(have && echo true || echo false)" "$d" \
      "$(running --video-source=camera && echo true || echo false)" \
      "$(running --audio-source=mic && echo true || echo false)" ;;
  install)
    pkexec pacman -S --needed --noconfirm scrcpy android-tools ;;
  pair)
    have || exit 3
    adb pair "$2" "$3" && connect ;;
  cam)
    have || exit 3; connect || exit 4
    if [ ! -e "$VID" ]; then pkexec modprobe v4l2loopback video_nr=42 card_label="Phone camera" exclusive_caps=1 || exit 5; sleep 0.5; fi
    exec scrcpy -s "$(device)" --video-source=camera --camera-facing="${2:-front}" --camera-size=1280x720 --no-audio \
         --v4l2-sink="$VID" --no-video-playback --no-window ;;
  mic)
    have || exit 3; connect || exit 4
    pactl list short sinks | grep -q daimler_phonemic || pactl load-module module-null-sink sink_name=daimler_phonemic sink_properties=device.description=Phone-mic-feed >/dev/null
    pactl list short sources | grep -q daimler_phone_mic || pactl load-module module-remap-source master=daimler_phonemic.monitor source_name=daimler_phone_mic source_properties='device.description="Phone microphone"' >/dev/null
    export SDL_AUDIODRIVER=pulseaudio PULSE_SINK=daimler_phonemic
    exec scrcpy -s "$(device)" --no-video --audio-source=mic --no-window ;;
  screen)  # the phone's screen in a window: use it with the mouse and keyboard (runs until the window closes)
    have || exit 3; connect || exit 4
    exec scrcpy -s "$(device)" --window-title="Phone · $(adb -s "$(device)" shell getprop ro.product.model 2>/dev/null | tr -d '\r')" \
         --stay-awake --turn-screen-off --max-size=1600 --video-bit-rate=8M --max-fps=60 \
         --keyboard=uhid --shortcut-mod=lctrl+lalt ;;
  unmic)   # remove the virtual microphone again
    for m in $(pactl list short modules | awk '/daimler_phone_mic|daimler_phonemic/ {print $1}'); do pactl unload-module "$m"; done ;;
esac
