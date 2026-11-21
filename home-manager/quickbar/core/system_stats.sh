#!/usr/bin/env bash

# CPU Usage from /proc/stat
STATE_FILE="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/quickbar_cpu_stat"
read -r _ user nice system idle iowait irq softirq steal _ < /proc/stat
curr_total=$((user + nice + system + idle + iowait + irq + softirq + steal))
curr_idle=$((idle + iowait))

cpu=0
if [ -f "$STATE_FILE" ]; then
    read -r last_total last_idle < "$STATE_FILE"
    if [ -n "$last_total" ] && [ -n "$last_idle" ]; then
        diff_total=$((curr_total - last_total))
        diff_idle=$((curr_idle - last_idle))
        if [ "$diff_total" -gt 0 ]; then
            cpu=$((( (diff_total - diff_idle) * 100 ) / diff_total))
        fi
    fi
fi
echo "$curr_total $curr_idle" > "$STATE_FILE"

# RAM Usage from /proc/meminfo
total=1
avail=1
while read -r key val _; do
    case "$key" in
        MemTotal:) total="$val" ;;
        MemAvailable:) avail="$val" ;;
    esac
    [ "$avail" -gt 1 ] && [ "$total" -gt 1 ] && break
done < /proc/meminfo
ram=$((( (total - avail) * 100 ) / total))

# CPU Temp from hwmon (preferring k10temp/coretemp/zenpower), fallback to thermal_zone
cpu_temp=0
for name_file in /sys/class/hwmon/hwmon*/name; do
    [ -f "$name_file" ] || continue
    read -r hw_name < "$name_file"
    case "$hw_name" in
        k10temp|coretemp|zenpower|cpu_thermal)
            hw_dir="${name_file%/name}"
            for t in "$hw_dir/temp1_input" "$hw_dir/temp2_input"; do
                if [ -f "$t" ]; then
                    read -r raw < "$t"
                    if [ -n "$raw" ] && [ "$raw" -gt 0 ]; then
                        cpu_temp=$((raw / 1000))
                        break 2
                    fi
                fi
            done
            ;;
    esac
done

if [ "$cpu_temp" -eq 0 ]; then
    for t in /sys/class/thermal/thermal_zone*/temp; do
        if [ -f "$t" ]; then
            read -r raw < "$t"
            if [ -n "$raw" ] && [ "$raw" -gt 0 ]; then
                cpu_temp=$((raw / 1000))
                break
            fi
        fi
    done
fi

# GPU Usage & Temp (avoid waking suspended NVIDIA dGPU)
gpu=0
gpu_temp=0
nvidia_active=0

for card in /sys/class/drm/card[0-9]; do
    [ -d "$card/device" ] || continue
    vendor=""
    status=""
    [ -f "$card/device/vendor" ] && read -r vendor < "$card/device/vendor"
    [ -f "$card/device/power/runtime_status" ] && read -r status < "$card/device/power/runtime_status"
    if [ "$vendor" = "0x10de" ] && [ "$status" = "active" ] && command -v nvidia-smi >/dev/null 2>&1; then
        nv_out=$(nvidia-smi --query-gpu=utilization.gpu,temperature.gpu --format=csv,noheader,nounits 2>/dev/null | head -n1)
        if [ -n "$nv_out" ]; then
            IFS=',' read -r nv_util nv_temp <<< "$nv_out"
            nv_util="${nv_util// /}"
            nv_temp="${nv_temp// /}"
            if [[ "$nv_util" =~ ^[0-9]+$ ]] && [[ "$nv_temp" =~ ^[0-9]+$ ]]; then
                gpu="$nv_util"
                gpu_temp="$nv_temp"
                nvidia_active=1
                break
            fi
        fi
    fi
done

if [ "$nvidia_active" -eq 0 ]; then
    for busy in /sys/class/drm/card[0-9]/device/gpu_busy_percent; do
        if [ -f "$busy" ]; then
            read -r raw_busy < "$busy"
            if [[ "$raw_busy" =~ ^[0-9]+$ ]]; then
                gpu="$raw_busy"
                break
            fi
        fi
    done
    for name_file in /sys/class/hwmon/hwmon*/name; do
        [ -f "$name_file" ] || continue
        read -r hw_name < "$name_file"
        case "$hw_name" in
            amdgpu|i915|xe)
                hw_dir="${name_file%/name}"
                for t in "$hw_dir/temp1_input" "$hw_dir/temp2_input"; do
                    if [ -f "$t" ]; then
                        read -r raw < "$t"
                        if [ -n "$raw" ] && [ "$raw" -gt 0 ]; then
                            gpu_temp=$((raw / 1000))
                            break 2
                        fi
                    fi
                done
                ;;
        esac
    done
fi

echo "$cpu $ram $cpu_temp $gpu $gpu_temp"
