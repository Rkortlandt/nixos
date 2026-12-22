package main

import (
	"bufio"
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"os"
	"os/exec"
	"os/signal"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"syscall"
	"time"
	"unsafe"
)

const defaultIRDevicePath = "/dev/v4l/by-path/pci-0000:65:00.4-usb-0:1:1.2-video-index0"

func resolveIRDevice() string {
	if resolved, err := filepath.EvalSymlinks(defaultIRDevicePath); err == nil && resolved != "" {
		return resolved
	}
	if _, err := os.Stat("/dev/video2"); err == nil {
		return "/dev/video2"
	}
	return ""
}

// findHowdyProcess scans /proc for an active Howdy face-recognition process
// (compare.py spawned by pam_howdy.so, or `howdy test`/`howdy add`) and
// returns its PID and authentication source ("sudo", "polkit", "quicklock", or "howdy").
func findHowdyProcess() (int, string) {
	entries, err := os.ReadDir("/proc")
	if err != nil {
		return 0, ""
	}
	selfPid := os.Getpid()

	for _, entry := range entries {
		if !entry.IsDir() {
			continue
		}
		pid, err := strconv.Atoi(entry.Name())
		if err != nil || pid <= 1 || pid == selfPid {
			continue
		}

		raw, err := os.ReadFile(filepath.Join("/proc", entry.Name(), "cmdline"))
		if err != nil || len(raw) == 0 {
			continue
		}

		parts := bytes.Split(raw, []byte{0})
		args := make([]string, 0, len(parts))
		for _, p := range parts {
			if len(p) > 0 {
				args = append(args, string(p))
			}
		}
		if len(args) == 0 {
			continue
		}

		isHowdyProc := false
		for i, arg := range args {
			if strings.HasSuffix(arg, "/howdy/compare.py") || arg == "compare.py" {
				isHowdyProc = true
				break
			}
			// Also match `howdy test` / `howdy add`
			base := filepath.Base(arg)
			if (base == "howdy" || strings.HasSuffix(arg, "/bin/howdy")) && i+1 < len(args) {
				sub := args[i+1]
				if sub == "test" || sub == "add" {
					isHowdyProc = true
					break
				}
			}
		}

		if isHowdyProc {
			return pid, resolveAuthSource(pid)
		}
	}
	return 0, ""
}

// resolveAuthSource walks up parent PIDs in /proc to label the caller (e.g. "sudo").
func resolveAuthSource(pid int) string {
	curr := pid
	for depth := 0; depth < 5 && curr > 1; depth++ {
		commBytes, err := os.ReadFile(fmt.Sprintf("/proc/%d/comm", curr))
		if err == nil {
			comm := strings.TrimSpace(string(commBytes))
			switch comm {
			case "sudo":
				return "sudo"
			case "polkit-agent-helper-1":
				return "polkit"
			case "quicklock":
				return "quicklock"
			}
		}

		statBytes, err := os.ReadFile(fmt.Sprintf("/proc/%d/stat", curr))
		if err != nil {
			break
		}
		// Format: pid (comm) state ppid ...
		closeParen := bytes.LastIndexByte(statBytes, ')')
		if closeParen == -1 || closeParen+2 >= len(statBytes) {
			break
		}
		fields := strings.Fields(string(statBytes[closeParen+2:]))
		if len(fields) < 2 {
			break
		}
		ppid, err := strconv.Atoi(fields[1])
		if err != nil || ppid <= 1 || ppid == curr {
			break
		}
		curr = ppid
	}
	return "howdy"
}

type journalEntry struct {
	Message          interface{} `json:"MESSAGE"`
	SyslogIdentifier string      `json:"SYSLOG_IDENTIFIER"`
	Comm             string      `json:"_COMM"`
}

func (e *journalEntry) msgString() string {
	switch v := e.Message.(type) {
	case string:
		return v
	case []interface{}:
		b := make([]byte, 0, len(v))
		for _, item := range v {
			if f, ok := item.(float64); ok {
				b = append(b, byte(f))
			}
		}
		return string(b)
	default:
		return ""
	}
}

func runPam() {
	ctx, cancel := signal.NotifyContext(context.Background(), syscall.SIGINT, syscall.SIGTERM)
	defer cancel()

	var mu sync.Mutex
	var lastOutcomeTime time.Time
	scanning := false

	emit := func(event, source string) {
		mu.Lock()
		defer mu.Unlock()
		if source == "" {
			source = "pam"
		}
		switch event {
		case "SCANNING":
			scanning = true
		case "SUCCESS", "FAILED":
			scanning = false
			lastOutcomeTime = time.Now()
		case "IDLE":
			if !scanning {
				return
			}
			scanning = false
			// If a journal outcome just arrived, don't immediately overwrite it with IDLE
			if time.Since(lastOutcomeTime) < 1200*time.Millisecond {
				return
			}
		}
		fmt.Printf("%s %s\n", event, source)
	}

	var wg sync.WaitGroup

	// 1. Zero-latency IR camera inotify watcher (filtered to real Howdy processes)
	wg.Add(1)
	go func() {
		defer wg.Done()
		watchIRDeviceLoop(ctx, emit)
	}()

	// 2. Journald watcher for Howdy / PAM auth results
	wg.Add(1)
	go func() {
		defer wg.Done()
		watchPamJournal(ctx, emit)
	}()

	<-ctx.Done()
	wg.Wait()
}

func watchIRDeviceLoop(ctx context.Context, emit func(string, string)) {
	for {
		select {
		case <-ctx.Done():
			return
		default:
		}

		devPath := resolveIRDevice()
		if devPath == "" {
			select {
			case <-ctx.Done():
				return
			case <-time.After(2 * time.Second):
				continue
			}
		}

		watchIRDevice(ctx, devPath, emit)

		// Device disappeared (e.g. suspend/resume) — pause briefly and re-attach
		select {
		case <-ctx.Done():
			return
		case <-time.After(1 * time.Second):
		}
	}
}

func watchIRDevice(ctx context.Context, devPath string, emit func(string, string)) {
	fd, err := syscall.InotifyInit1(syscall.IN_CLOEXEC | syscall.IN_NONBLOCK)
	if err != nil {
		return
	}
	defer syscall.Close(fd)

	mask := uint32(syscall.IN_OPEN | syscall.IN_DELETE_SELF | syscall.IN_ATTRIB)
	if _, err := syscall.InotifyAddWatch(fd, devPath, mask); err != nil {
		return
	}

	buf := make([]byte, 4096)
	var trackMu sync.Mutex
	activePid := 0

	for {
		select {
		case <-ctx.Done():
			return
		default:
		}

		n, err := syscall.Read(fd, buf)
		if err != nil {
			if err == syscall.EAGAIN || err == syscall.EWOULDBLOCK {
				time.Sleep(40 * time.Millisecond)
				continue
			}
			return
		}
		if n < syscall.SizeofInotifyEvent {
			continue
		}

		offset := 0
		for offset+syscall.SizeofInotifyEvent <= n {
			ev := (*syscall.InotifyEvent)(unsafe.Pointer(&buf[offset]))
			offset += syscall.SizeofInotifyEvent + int(ev.Len)

			if ev.Mask&(syscall.IN_DELETE_SELF|syscall.IN_IGNORED) != 0 {
				return
			}

			if ev.Mask&syscall.IN_OPEN != 0 {
				pid, source := findHowdyProcess()
				if pid == 0 {
					// Opened by a non-Howdy process (PipeWire, browser, etc.) — ignore
					continue
				}

				trackMu.Lock()
				alreadyTracked := (activePid == pid)
				if !alreadyTracked {
					activePid = pid
				}
				trackMu.Unlock()

				if !alreadyTracked {
					emit("SCANNING", source)
					go func(trackedPid int, src string) {
						defer func() {
							trackMu.Lock()
							if activePid == trackedPid {
								activePid = 0
							}
							trackMu.Unlock()
						}()

						deadline := time.Now().Add(15 * time.Second)
						procPath := fmt.Sprintf("/proc/%d", trackedPid)
						for time.Now().Before(deadline) {
							select {
							case <-ctx.Done():
								return
							case <-time.After(80 * time.Millisecond):
							}
							if _, err := os.Stat(procPath); err != nil {
								break
							}
						}

						// Brief grace window so journald outcome can arrive before IDLE
						select {
						case <-ctx.Done():
							return
						case <-time.After(300 * time.Millisecond):
						}
						emit("IDLE", src)
					}(pid, source)
				}
			}
		}
	}
}

func watchPamJournal(ctx context.Context, emit func(string, string)) {
	cmd := exec.CommandContext(ctx, "journalctl", "-f", "-n", "0", "-o", "json")
	stdout, err := cmd.StdoutPipe()
	if err != nil {
		return
	}
	if err := cmd.Start(); err != nil {
		return
	}

	scanner := bufio.NewScanner(stdout)
	scanner.Buffer(make([]byte, 64*1024), 512*1024)

	for scanner.Scan() {
		line := scanner.Bytes()
		var entry journalEntry
		if err := json.Unmarshal(line, &entry); err != nil {
			continue
		}

		ident := strings.ToLower(entry.SyslogIdentifier)
		comm := strings.ToLower(entry.Comm)
		msg := entry.msgString()
		lower := strings.ToLower(msg)

		isAuthService := ident == "sudo" ||
			ident == "polkit-agent-helper-1" ||
			ident == "quicklock" ||
			strings.Contains(ident, "howdy") ||
			strings.Contains(comm, "howdy")
		if !isAuthService {
			continue
		}

		isHowdy := strings.Contains(ident, "howdy") ||
			strings.Contains(comm, "howdy") ||
			strings.Contains(lower, "pam_howdy") ||
			strings.Contains(lower, "howdy")
		if !isHowdy {
			continue
		}

		source := ident
		if source == "" {
			source = comm
		}
		if source == "" {
			source = "pam"
		}

		switch {
		case strings.Contains(lower, "identified face") ||
			strings.Contains(lower, "login approved") ||
			strings.Contains(lower, "authentication succeeded"):
			emit("SUCCESS", source)
		case strings.Contains(lower, "timeout reached") ||
			strings.Contains(lower, "no face detected") ||
			strings.Contains(lower, "unknown face") ||
			strings.Contains(lower, "no face model") ||
			strings.Contains(lower, "failed") ||
			strings.Contains(lower, "error"):
			emit("FAILED", source)
		case strings.Contains(lower, "attempting facial") ||
			strings.Contains(lower, "identifying face"):
			emit("SCANNING", source)
		}
	}

	_ = cmd.Wait()
}
