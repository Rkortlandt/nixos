package main

import (
	"fmt"
	"os"
)

func main() {
	if len(os.Args) < 2 {
		fmt.Fprintln(os.Stderr, "usage: quickbar-helper <backlight|stats|accent|pam> [args...]")
		os.Exit(1)
	}

	switch os.Args[1] {
	case "backlight":
		runBacklight()
	case "stats":
		runStats()
	case "pam":
		runPam()
	case "accent":
		art := ""
		fallback := "#0ea16f"
		if len(os.Args) > 2 {
			art = os.Args[2]
		}
		if len(os.Args) > 3 {
			fallback = os.Args[3]
		}
		fmt.Println(extractAccent(art, fallback))
	default:
		fmt.Fprintf(os.Stderr, "unknown subcommand: %s\n", os.Args[1])
		os.Exit(1)
	}
}
