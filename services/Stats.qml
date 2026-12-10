pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs

// CPU / RAM / GPU numbers for Control Center. Only polls while something shows them (watchers > 0).
// The NVIDIA card is only asked when it's already awake: asking a sleeping dGPU (nvidia-smi) would
// wake it and cost battery, so then it just says "asleep".
Singleton {
    id: root
    property int watchers: 0
    property real cpu: 0          // 0..1
    property real cpuTemp: 0      // °C
    property real ramUsed: 0      // GiB
    property real ramTotal: 1
    property real gpu: 0          // AMD integrated GPU load, 0..1
    property real gpuTemp: 0
    property string nvState: ""   // "active" | "suspended" | "" (no NVIDIA card)
    property real nv: 0
    property real nvTemp: 0
    property real nvMem: 0        // GiB used
    property var _prev: null

    Process {
        id: proc
        command: ["sh", "-c", `
            head -1 /proc/stat
            grep -E '^(MemTotal|MemAvailable):' /proc/meminfo
            for h in /sys/class/hwmon/hwmon*; do n=$(cat $h/name)
              case $n in k10temp|coretemp) echo "CT $(cat $h/temp1_input)";; amdgpu) echo "GT $(cat $h/temp1_input 2>/dev/null)";; esac; done
            for f in /sys/class/drm/card*/device/gpu_busy_percent; do [ -r "$f" ] && echo "GB $(cat $f)" && break; done
            d=$(ls -d /sys/bus/pci/drivers/nvidia/0000:* 2>/dev/null | head -1)
            if [ -n "$d" ]; then s=$(cat $d/power/runtime_status); echo "NS $s"
              [ "$s" = active ] && command -v nvidia-smi >/dev/null && nvidia-smi --query-gpu=utilization.gpu,temperature.gpu,memory.used --format=csv,noheader,nounits | sed 's/^/NV /'; fi`]
        stdout: StdioCollector {
            onStreamFinished: {
                let nvSeen = false;
                for (const l of text.split("\n")) {
                    const p = l.trim().split(/[\s,]+/);
                    if (p[0] === "cpu") {
                        const n = p.slice(1, 9).map(Number), idle = n[3] + n[4], total = n.reduce((a, b) => a + b, 0);
                        if (root._prev) { const dt = total - root._prev.total; if (dt > 0) root.cpu = 1 - (idle - root._prev.idle) / dt; }
                        root._prev = { idle, total };
                    }
                    else if (p[0] === "MemTotal:") root.ramTotal = Number(p[1]) / 1048576;
                    else if (p[0] === "MemAvailable:") root.ramUsed = root.ramTotal - Number(p[1]) / 1048576;
                    else if (p[0] === "CT") root.cpuTemp = Number(p[1]) / 1000;
                    else if (p[0] === "GT" && p[1]) root.gpuTemp = Number(p[1]) / 1000;
                    else if (p[0] === "GB") root.gpu = Number(p[1]) / 100;
                    else if (p[0] === "NS") root.nvState = p[1];
                    else if (p[0] === "NV") { nvSeen = true; root.nv = Number(p[1]) / 100; root.nvTemp = Number(p[2]); root.nvMem = Number(p[3]) / 1024; }
                }
                if (!nvSeen) { root.nv = 0; root.nvTemp = 0; }
            }
        }
    }
    Timer {
        running: root.watchers > 0
        repeat: true; interval: 1500; triggeredOnStart: true
        onTriggered: proc.running = true
    }
}
