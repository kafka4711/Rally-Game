package main

import (
	"archive/zip"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestVersions(t *testing.T) {
	for _, c := range []struct {
		v, old string
		want   bool
	}{
		{"0.2.3.1", "0.2.3", true}, {"0.2.3", "0.2.3.1", false},
		{"0.2.3.1", "0.2.3.1", false}, {"0.2.3.0", "0.2.3", false},
		{"0.2.3.10", "0.2.3.9", true}, {"0.2.4", "0.2.3.10", true},
		{"0.2.3.01", "0.2.3", false}, {"0.2.3.1.1", "0.2.3", false},
		{"0.10.0", "0.9.9", true}, {"0.1.0", "0.1.0", false}, {"1.0.0", "2.0.0", false}, {"1.0.0-beta.1", "0.1.0", false},
	} {
		if newer(c.v, c.old) != c.want {
			t.Fatal(c)
		}
	}
}
func TestOffer(t *testing.T) {
	repository = "turboturke/rallye-spiel"
	name := "Rallye3D-0.2.3.1-" + platform() + ".zip"
	a := asset{Name: name, Size: 123, Digest: "sha256:" + strings.Repeat("a", 64), URL: "https://github.com/" + repository + "/releases/download/v0.2.3.1/" + name}
	r := release{Tag: "v0.2.3.1", Assets: []asset{a}}
	o, err := selectRelease(r, "0.2.3")
	if err != nil || o.Version != "0.2.3.1" {
		t.Fatal(o, err)
	}
	r.Assets[0].Digest = ""
	if _, err := selectRelease(r, "0.2.3"); err == nil {
		t.Fatal("Prüfsumme fehlt")
	}
}
func TestArchive(t *testing.T) {
	for _, name := range []string{"Rallye3D.exe", "../Rallye3D.exe", "unterordner/Rallye3D.exe", "andere.exe"} {
		dir := t.TempDir()
		f, err := os.Create(filepath.Join(dir, "input.zip"))
		if err != nil {
			t.Fatal(err)
		}
		z := zip.NewWriter(f)
		w, err := z.Create(name)
		if err != nil {
			t.Fatal(err)
		}
		w.Write([]byte("Test"))
		z.Close()
		f.Close()
		stage := filepath.Join(dir, "stage")
		os.Mkdir(stage, 0700)
		err = unpack(f.Name(), stage, false)
		if (err == nil) != (name == "Rallye3D.exe") {
			t.Fatal(name, err)
		}
	}
}
