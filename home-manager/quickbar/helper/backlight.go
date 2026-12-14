package main

import (
	"bufio"
	"context"
	"fmt"
	"io"
	"os"
	"os/exec"
	"os/signal"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"syscall"
	"time"
)

func firstGlob(pattern string) string {
	matches, err := filepath.Glob(pattern)
	if err != nil || len(matches) == 0 {
		return ""
	}
	return matches[0]
}

func readIntFile(path string, def int) int {
	if path == "" {
		return def
	}
	b, err := os.ReadFile(path)
	if err != nil {
		return def
	}
	v, err := strconv.Atoi(strings.TrimSpace(string(b)))
	if err != nil {
		return def
	}
	return v
}

func runBacklight() {
	screenCurPath := firstGlob("/sys/class/backlight/*/brightness")
	screenMaxPath := firstGlob("/sys/class/backlight/*/max_brightness")
	kbdCurPath := firstGlob("/sys/class/leds/*kbd_backlight*/brightness")
	kbdMaxPath := firstGlob("/sys/class/leds/*kbd_backlight*/max_brightness")

	screenMax := readIntFile(screenMaxPath, 100)
	kbdMax := readIntFile(kbdMaxPath, 1)
	screenCur := readIntFile(screenCurPath, 100)
	kbdCur := readIntFile(kbdCurPath, 0)

	var mu sync.Mutex
	lastScreen := screenCur
	lastKbd := kbdCur

	emit := func(key string, val int) {
		mu.Lock()
		defer mu.Unlock()
		fmt.Printf("%s %d\n", key, val)
	}

	emitScreenIfChanged := func() {
		if screenCurPath == "" {
			return
		}
		v := readIntFile(screenCurPath, -1)
		if v < 0 {
			return
		}
		mu.Lock()
		if v != lastScreen {
			lastScreen = v
			fmt.Printf("SCREEN %d\n", v)
		}
		mu.Unlock()
	}

	emitKbdIfChanged := func() {
		if kbdCurPath == "" {
			return
		}
		v := readIntFile(kbdCurPath, -1)
		if v < 0 {
			return
		}
		mu.Lock()
		if v != lastKbd {
			lastKbd = v
			fmt.Printf("KBD %d\n", v)
		}
		mu.Unlock()
	}

	emit("MAX_SCREEN", screenMax)
	emit("MAX_KBD", kbdMax)
	emit("SCREEN", screenCur)
	emit("KBD", kbdCur)

	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()

	// Cancel on signals
	sigCh := make(chan os.Signal, 2)
	signal.Notify(sigCh, syscall.SIGINT, syscall.SIGTERM, syscall.SIGHUP, syscall.SIGPIPE)
	go func() {
		<-sigCh
		cancel()
	}()

	// Cancel when parent closes stdin (clean teardown on Quickshell reload/exit)
	go func() {
		buf := make([]byte, 64)
		for {
			_, err := os.Stdin.Read(buf)
			if err != nil {
				if err == io.EOF || err != nil {
					cancel()
					return
				}
			}
		}
	}()

	// Event-driven screen brightness monitor via udevadm
	if screenCurPath != "" {
		go func() {
			cmd := exec.CommandContext(ctx, "udevadm", "monitor", "--subsystem-match=backlight", "--udev")
			stdout, err := cmd.StdoutPipe()
			if err != nil {
				return
			}
			if err := cmd.Start(); err != nil {
				return
			}
			scanner := bufio.NewScanner(stdout)
			for scanner.Scan() {
				line := scanner.Text()
				if strings.Contains(line, "change") && strings.Contains(line, "backlight") {
					emitScreenIfChanged()
				}
			}
			_ = cmd.Wait()
		}()
	}

	// Fast 80ms sysfs poll for keyboard backlight & screen fallback
	ticker := time.NewTicker(80 * time.Millisecond)
	defer ticker.Stop()

	ppid := os.Getppid()
	for {
		select {
		case <-ctx.Done():
			return
		case <-ticker.C:
			if ppid > 1 && os.Getppid() != ppid {
				cancel()
				return
			}
			emitKbdIfChanged()
			emitScreenIfChanged()
		}
	}
}
