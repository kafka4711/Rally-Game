package main

import (
	"debug/pe"
	"errors"
	"os/exec"
	"syscall"
)

func validateBinary(name string) error {
	f, err := pe.Open(name)
	if err != nil {
		return err
	}
	defer f.Close()
	if f.Machine != pe.IMAGE_FILE_MACHINE_AMD64 {
		return errors.New("Das Paket enthält keine Windows-x64-Anwendung.")
	}
	return nil
}
func waitParent(pid int) error {
	h, err := syscall.OpenProcess(syscall.SYNCHRONIZE, false, uint32(pid))
	if err == syscall.Errno(87) {
		return nil
	}
	if err != nil {
		return err
	}
	defer syscall.CloseHandle(h)
	result, err := syscall.WaitForSingleObject(h, 60000)
	if err != nil {
		return err
	}
	if result != syscall.WAIT_OBJECT_0 {
		return errors.New("Das Spiel wurde nicht rechtzeitig beendet.")
	}
	return nil
}
func launch(name string) error {
	cmd := exec.Command(name)
	if err := cmd.Start(); err != nil {
		return err
	}
	return cmd.Process.Release()
}
