package main

import (
	"bufio"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
)

func readCPUUsage() int {
	f, err := os.Open("/proc/stat")
	if err != nil {
		return 0
	}
	defer f.Close()

	scanner := bufio.NewScanner(f)
	if !scanner.Scan() {
		return 0
	}
	fields := strings.Fields(scanner.Text())
	if len(fields) < 9 || fields[0] != "cpu" {
		return 0
	}

	var vals [8]uint64
	for i := 0; i < 8; i++ {
		v, err := strconv.ParseUint(fields[i+1], 10, 64)
		if err != nil {
			return 0
		}
		vals[i] = v
	}

	currTotal := vals[0] + vals[1] + vals[2] + vals[3] + vals[4] + vals[5] + vals[6] + vals[7]
	currIdle := vals[3] + vals[4]

	runtimeDir := os.Getenv("XDG_RUNTIME_DIR")
	if runtimeDir == "" {
		runtimeDir = fmt.Sprintf("/run/user/%d", os.Getuid())
	}
	stateFile := filepath.Join(runtimeDir, "quickbar_cpu_stat")

	cpu := 0
	if b, err := os.ReadFile(stateFile); err == nil {
		parts := strings.Fields(string(b))
		if len(parts) >= 2 {
			lastTotal, err1 := strconv.ParseUint(parts[0], 10, 64)
			lastIdle, err2 := strconv.ParseUint(parts[1], 10, 64)
			if err1 == nil && err2 == nil && currTotal > lastTotal {
				diffTotal := currTotal - lastTotal
				diffIdle := uint64(0)
				if currIdle > lastIdle {
					diffIdle = currIdle - lastIdle
				}
				if diffTotal > 0 && diffTotal >= diffIdle {
					cpu = int(((diffTotal - diffIdle) * 100) / diffTotal)
				}
			}
		}
	}

	_ = os.WriteFile(stateFile, []byte(fmt.Sprintf("%d %d\n", currTotal, currIdle)), 0600)
	return cpu
}

func readRAMUsage() int {
	f, err := os.Open("/proc/meminfo")
	if err != nil {
		return 0
	}
	defer f.Close()

	var total, avail uint64
	scanner := bufio.NewScanner(f)
	for scanner.Scan() {
		fields := strings.Fields(scanner.Text())
		if len(fields) < 2 {
			continue
		}
		switch fields[0] {
		case "MemTotal:":
			total, _ = strconv.ParseUint(fields[1], 10, 64)
		case "MemAvailable:":
			avail, _ = strconv.ParseUint(fields[1], 10, 64)
		}
		if total > 0 && avail > 0 {
			break
		}
	}
	if total == 0 || avail > total {
		return 0
	}
	return int(((total - avail) * 100) / total)
}

func readHwmonTemp(allowedNames map[string]bool) int {
	matches, err := filepath.Glob("/sys/class/hwmon/hwmon*/name")
	if err != nil {
		return 0
	}
	for _, nameFile := range matches {
		b, err := os.ReadFile(nameFile)
		if err != nil {
			continue
		}
		if !allowedNames[strings.TrimSpace(string(b))] {
			continue
		}
		hwDir := filepath.Dir(nameFile)
		for _, candidate := range []string{"temp1_input", "temp2_input"} {
			raw := readIntFile(filepath.Join(hwDir, candidate), 0)
			if raw > 0 {
				return raw / 1000
			}
		}
	}
	return 0
}

func readCPUTemp() int {
	t := readHwmonTemp(map[string]bool{
		"k10temp":     true,
		"coretemp":    true,
		"zenpower":    true,
		"cpu_thermal": true,
	})
	if t > 0 {
		return t
	}
	zones, err := filepath.Glob("/sys/class/thermal/thermal_zone*/temp")
	if err != nil {
		return 0
	}
	for _, z := range zones {
		raw := readIntFile(z, 0)
		if raw > 0 {
			return raw / 1000
		}
	}
	return 0
}

func readGPUStats() (int, int) {
	cards, _ := filepath.Glob("/sys/class/drm/card[0-9]")
	for _, card := range cards {
		vendorBytes, err := os.ReadFile(filepath.Join(card, "device/vendor"))
		if err != nil {
			continue
		}
		statusBytes, err := os.ReadFile(filepath.Join(card, "device/power/runtime_status"))
		if err != nil {
			continue
		}
		vendor := strings.TrimSpace(string(vendorBytes))
		status := strings.TrimSpace(string(statusBytes))
		if vendor == "0x10de" && status == "active" {
			if nvPath, err := exec.LookPath("nvidia-smi"); err == nil {
				out, err := exec.Command(nvPath, "--query-gpu=utilization.gpu,temperature.gpu", "--format=csv,noheader,nounits").Output()
				if err == nil {
					line := strings.TrimSpace(strings.SplitN(string(out), "\n", 2)[0])
					parts := strings.Split(line, ",")
					if len(parts) >= 2 {
						u, err1 := strconv.Atoi(strings.TrimSpace(parts[0]))
						t, err2 := strconv.Atoi(strings.TrimSpace(parts[1]))
						if err1 == nil && err2 == nil {
							return u, t
						}
					}
				}
			}
		}
	}

	gpu := 0
	busyFiles, _ := filepath.Glob("/sys/class/drm/card[0-9]/device/gpu_busy_percent")
	for _, bf := range busyFiles {
		v := readIntFile(bf, -1)
		if v >= 0 {
			gpu = v
			break
		}
	}

	gpuTemp := readHwmonTemp(map[string]bool{
		"amdgpu": true,
		"i915":   true,
		"xe":     true,
	})
	return gpu, gpuTemp
}

func runStats() {
	cpu := readCPUUsage()
	ram := readRAMUsage()
	cpuTemp := readCPUTemp()
	gpu, gpuTemp := readGPUStats()
	fmt.Printf("%d %d %d %d %d\n", cpu, ram, cpuTemp, gpu, gpuTemp)
}
