package main

import (
	"bufio"
	"context"
	"encoding/json"
	"fmt"
	"os"
	"os/exec"
	"os/signal"
	"path/filepath"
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

	// 1. Zero-latency IR camera inotify watcher
	devPath := resolveIRDevice()
	if devPath != "" {
		wg.Add(1)
		go func() {
			defer wg.Done()
			watchIRDevice(ctx, devPath, emit)
		}()
	}

	// 2. Journald watcher for Howdy / PAM auth results
	wg.Add(1)
	go func() {
		defer wg.Done()
		watchPamJournal(ctx, emit)
	}()

	<-ctx.Done()
	wg.Wait()
}

func watchIRDevice(ctx context.Context, devPath string, emit func(string, string)) {
	fd, err := syscall.InotifyInit1(syscall.IN_CLOEXEC | syscall.IN_NONBLOCK)
	if err != nil {
		return
	}
	defer syscall.Close(fd)

	mask := uint32(syscall.IN_OPEN | syscall.IN_CLOSE_NOWRITE | syscall.IN_CLOSE_WRITE)
	if _, err := syscall.InotifyAddWatch(fd, devPath, mask); err != nil {
		return
	}

	buf := make([]byte, 4096)
	openCount := 0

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

			if ev.Mask&syscall.IN_OPEN != 0 {
				openCount++
				if openCount == 1 {
					emit("SCANNING", "howdy")
				}
			}
			if ev.Mask&(syscall.IN_CLOSE_NOWRITE|syscall.IN_CLOSE_WRITE) != 0 {
				if openCount > 0 {
					openCount--
				}
				if openCount == 0 {
					// Brief grace window so journald outcome can arrive before IDLE
					go func() {
						time.Sleep(250 * time.Millisecond)
						emit("IDLE", "howdy")
					}()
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

		isHowdy := strings.Contains(ident, "howdy") ||
			strings.Contains(comm, "howdy") ||
			strings.Contains(lower, "pam_howdy") ||
			strings.Contains(lower, "howdy")

		isPamAuth := isHowdy || ident == "sudo" || ident == "polkit-agent-helper-1" || ident == "quicklock"
		if !isPamAuth {
			continue
		}

		source := ident
		if source == "" {
			source = comm
		}
		if source == "" {
			source = "pam"
		}

		if isHowdy {
			switch {
			case strings.Contains(lower, "identified face") ||
				strings.Contains(lower, "login approved") ||
				strings.Contains(lower, "authentication succeeded"):
				emit("SUCCESS", source)
			case strings.Contains(lower, "timeout reached") ||
				strings.Contains(lower, "no face detected") ||
				strings.Contains(lower, "unknown face") ||
				strings.Contains(lower, "failed") ||
				strings.Contains(lower, "error"):
				emit("FAILED", source)
			case strings.Contains(lower, "attempting facial") ||
				strings.Contains(lower, "identifying face"):
				emit("SCANNING", source)
			}
		}
	}

	_ = cmd.Wait()
}
