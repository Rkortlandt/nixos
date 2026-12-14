package main

import (
	"bytes"
	"fmt"
	"image"
	_ "image/gif"
	_ "image/jpeg"
	_ "image/png"
	"io"
	"math"
	"net/http"
	"net/url"
	"os"
	"os/exec"
	"strings"
	"time"
)

func rgbToHSL(r, g, b float64) (h, l, s float64) {
	maxV := math.Max(r, math.Max(g, b))
	minV := math.Min(r, math.Min(g, b))
	l = (maxV + minV) / 2.0
	if maxV == minV {
		return 0, l, 0
	}
	d := maxV - minV
	if l > 0.5 {
		s = d / (2.0 - maxV - minV)
	} else {
		s = d / (maxV + minV)
	}
	switch maxV {
	case r:
		h = (g - b) / d
		if g < b {
			h += 6
		}
	case g:
		h = (b-r)/d + 2
	case b:
		h = (r-g)/d + 4
	}
	h /= 6.0
	return h, l, s
}

func loadImageBytes(artInput string) ([]byte, error) {
	u, err := url.PathUnescape(strings.TrimSpace(artInput))
	if err != nil {
		u = strings.TrimSpace(artInput)
	}
	if u == "" {
		return nil, fmt.Errorf("empty input")
	}

	if strings.HasPrefix(u, "file://") {
		return os.ReadFile(strings.TrimPrefix(u, "file://"))
	}

	if strings.HasPrefix(u, "http://") || strings.HasPrefix(u, "https://") {
		client := &http.Client{Timeout: 2500 * time.Millisecond}
		req, err := http.NewRequest("GET", u, nil)
		if err != nil {
			return nil, err
		}
		req.Header.Set("User-Agent", "Mozilla/5.0")
		resp, err := client.Do(req)
		if err != nil {
			return nil, err
		}
		defer resp.Body.Close()
		if resp.StatusCode < 200 || resp.StatusCode >= 300 {
			return nil, fmt.Errorf("http %d", resp.StatusCode)
		}
		return io.ReadAll(io.LimitReader(resp.Body, 16<<20))
	}

	return os.ReadFile(u)
}

func decodeImage(data []byte) (image.Image, error) {
	img, _, err := image.Decode(bytes.NewReader(data))
	if err == nil {
		return img, nil
	}
	// Fallback via ImageMagick for formats not in Go stdlib (e.g. WebP/AVIF)
	magickPath, lookErr := exec.LookPath("magick")
	if lookErr != nil {
		return nil, err
	}
	cmd := exec.Command(magickPath, "-", "-scale", "32x32!", "png:-")
	cmd.Stdin = bytes.NewReader(data)
	out, runErr := cmd.Output()
	if runErr != nil {
		return nil, err
	}
	img, _, err = image.Decode(bytes.NewReader(out))
	return img, err
}

type colorBucket struct {
	rSum, gSum, bSum uint64
	count            int
}

func extractAccent(artInput, fallback string) string {
	data, err := loadImageBytes(artInput)
	if err != nil || len(data) == 0 {
		return fallback
	}

	img, err := decodeImage(data)
	if err != nil {
		return fallback
	}

	bounds := img.Bounds()
	w := bounds.Dx()
	h := bounds.Dy()
	if w <= 0 || h <= 0 {
		return fallback
	}

	// Sample a 32x32 grid into 4-bit quantized RGB buckets (4096 max buckets)
	const grid = 32
	buckets := make(map[uint16]*colorBucket, 64)

	for gy := 0; gy < grid; gy++ {
		y := bounds.Min.Y + (gy*h)/grid
		for gx := 0; gx < grid; gx++ {
			x := bounds.Min.X + (gx*w)/grid
			r16, g16, b16, a16 := img.At(x, y).RGBA()
			if a16 < 0x8000 {
				continue
			}
			r := uint8(r16 >> 8)
			g := uint8(g16 >> 8)
			b := uint8(b16 >> 8)

			key := (uint16(r>>4) << 8) | (uint16(g>>4) << 4) | uint16(b>>4)
			bk := buckets[key]
			if bk == nil {
				bk = &colorBucket{}
				buckets[key] = bk
			}
			bk.rSum += uint64(r)
			bk.gSum += uint64(g)
			bk.bSum += uint64(b)
			bk.count++
		}
	}

	bestColor := ""
	bestScore := -1.0
	fallbackColor := ""
	maxCount := -1

	for _, bk := range buckets {
		if bk.count == 0 {
			continue
		}
		r := float64(bk.rSum/uint64(bk.count)) / 255.0
		g := float64(bk.gSum/uint64(bk.count)) / 255.0
		b := float64(bk.bSum/uint64(bk.count)) / 255.0

		hexCode := fmt.Sprintf("#%02x%02x%02x",
			uint8(bk.rSum/uint64(bk.count)),
			uint8(bk.gSum/uint64(bk.count)),
			uint8(bk.bSum/uint64(bk.count)),
		)

		_, l, s := rgbToHSL(r, g, b)

		if bk.count > maxCount && l >= 0.15 && l <= 0.85 {
			maxCount = bk.count
			fallbackColor = hexCode
		}

		var score float64
		if l < 0.15 || l > 0.90 || s < 0.12 {
			score = s * 0.05
		} else {
			lightnessDist := math.Abs(l - 0.52)
			lightnessScore := math.Max(0.1, 1.0-lightnessDist*1.5)
			countBoost := math.Min(float64(bk.count)/400.0, 0.6)
			score = math.Pow(s, 1.1) * lightnessScore * (1.0 + countBoost)
		}

		if score > bestScore {
			bestScore = score
			bestColor = hexCode
		}
	}

	if bestColor != "" && bestScore > 0.08 {
		return bestColor
	}
	if fallbackColor != "" {
		return fallbackColor
	}
	return fallback
}
