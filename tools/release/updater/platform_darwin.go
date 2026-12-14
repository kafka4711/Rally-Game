package main

import (
	"errors"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"syscall"
	"time"
)

func validateBinary(app string) error {
	plist := filepath.Join(app, "Contents", "Info.plist")
	id, err := exec.Command("/usr/bin/plutil", "-extract", "CFBundleIdentifier", "raw", "-o", "-", plist).Output()
	if err != nil || strings.TrimSpace(string(id)) != "io.github.turboturke.rallye3d" {
		return errors.New("Unerwartete macOS-Anwendungskennung.")
	}
	name, err := exec.Command("/usr/bin/plutil", "-extract", "CFBundleExecutable", "raw", "-o", "-", plist).Output()
	exe := strings.TrimSpace(string(name))
	if err != nil || filepath.Base(exe) != exe || exe == "" {
		return errors.New("Ungültiges App-Bundle.")
	}
	if _, err := os.Stat(filepath.Join(app, "Contents", "MacOS", exe)); err != nil {
		return errors.New("Die Anwendung im Paket ist unvollständig.")
	}
	if err := exec.Command("/usr/bin/codesign", "--verify", "--deep", "--strict", app).Run(); err != nil {
		return errors.New("Die macOS-Codesignatur ist ungültig.")
	}
	return nil
}
func waitParent(pid int) error {
	until := time.Now().Add(time.Minute)
	for time.Now().Before(until) {
		if err := syscall.Kill(pid, 0); err == syscall.ESRCH {
			return nil
		} else if err != nil {
			return err
		}
		time.Sleep(150 * time.Millisecond)
	}
	return errors.New("Das Spiel wurde nicht rechtzeitig beendet.")
}
func launch(app string) error { return exec.Command("/usr/bin/open", "-n", app).Run() }
