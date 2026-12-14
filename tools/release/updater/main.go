// Der Helfer lädt ausschließlich stabile Pakete des eingestellten GitHub-Projekts.
package main

import (
	"archive/zip"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"os"
	"path"
	"path/filepath"
	"regexp"
	"runtime"
	"strconv"
	"strings"
	"time"
)

var repository string // Beim Bauen aus channel.json gesetzt.
// Die optionale vierte Zahl bezeichnet eine Korrektur innerhalb einer Version.
const number = "(0|[1-9][0-9]{0,8})"

var versionPattern = regexp.MustCompile("^" + number + `\.` + number + `\.` + number + `(?:\.` + number + `)?$`)

const limit = 512 << 20

type asset struct {
	Name   string
	Size   int64
	Digest string
	URL    string `json:"browser_download_url"`
}
type release struct {
	Tag        string `json:"tag_name"`
	Draft      bool
	Prerelease bool
	Assets     []asset
}
type offer struct {
	Version string
	Package asset
}

func newer(next, current string) bool {
	a, b := versionPattern.FindStringSubmatch(next), versionPattern.FindStringSubmatch(current)
	if a == nil || b == nil {
		return false
	}
	// Eine fehlende vierte Zahl entspricht der Revision null.
	for i := 1; i < len(a); i++ {
		x, _ := strconv.Atoi(a[i])
		y, _ := strconv.Atoi(b[i])
		if x != y {
			return x > y
		}
	}
	return false
}

func platform() string {
	if runtime.GOOS == "darwin" {
		return "macos-universal"
	}
	return "windows-x86_64"
}

func selectRelease(r release, current string) (offer, error) {
	v, ok := strings.CutPrefix(r.Tag, "v")
	if !ok || !versionPattern.MatchString(v) || r.Draft || r.Prerelease {
		return offer{}, errors.New("Keine gültige stabile Release gefunden.")
	}
	if !newer(v, current) {
		return offer{}, nil
	}
	name := "Rallye3D-" + v + "-" + platform() + ".zip"
	wantURL := "https://github.com/" + repository + "/releases/download/" + r.Tag + "/" + name
	for _, a := range r.Assets {
		if a.Name != name {
			continue
		}
		sum, found := strings.CutPrefix(a.Digest, "sha256:")
		raw, err := hex.DecodeString(sum)
		if a.URL != wantURL || !found || err != nil || len(raw) != 32 || a.Size <= 0 || a.Size > limit {
			break
		}
		return offer{v, a}, nil
	}
	return offer{}, errors.New("Für dieses Betriebssystem fehlt ein geprüftes Release-Paket.")
}

func get(address string, timeout time.Duration) (*http.Response, error) {
	client := http.Client{Timeout: timeout, CheckRedirect: func(req *http.Request, via []*http.Request) error {
		host := req.URL.Hostname()
		if len(via) > 7 || req.URL.Scheme != "https" || !(host == "github.com" || strings.HasSuffix(host, ".githubusercontent.com")) {
			return errors.New("Unerwartete Download-Weiterleitung.")
		}
		return nil
	}}
	req, err := http.NewRequest("GET", address, nil)
	if err != nil {
		return nil, err
	}
	req.Header.Set("User-Agent", "Rallye3D-Desktop-Updater")
	resp, err := client.Do(req)
	if err != nil {
		return nil, errors.New("GitHub ist nicht erreichbar. Bitte die Internetverbindung prüfen.")
	}
	if resp.StatusCode != 200 {
		resp.Body.Close()
		return nil, fmt.Errorf("GitHub antwortet mit HTTP %d. Bitte später erneut versuchen.", resp.StatusCode)
	}
	return resp, nil
}

func latest(current string) (offer, error) {
	resp, err := get("https://api.github.com/repos/"+repository+"/releases/latest", 20*time.Second)
	if err != nil {
		return offer{}, err
	}
	defer resp.Body.Close()
	var r release
	if err = json.NewDecoder(io.LimitReader(resp.Body, 2<<20)).Decode(&r); err != nil {
		return offer{}, errors.New("Die Release-Antwort ist unlesbar.")
	}
	return selectRelease(r, current)
}

type progressWriter struct {
	path           string
	written, total int64
	last           time.Time
}

func (w *progressWriter) Write(b []byte) (int, error) {
	w.written += int64(len(b))
	if time.Since(w.last) > 250*time.Millisecond {
		os.WriteFile(w.path, []byte(strconv.FormatInt(w.written*100/w.total, 10)), 0600)
		w.last = time.Now()
	}
	return len(b), nil
}

func download(a asset, dest, progress string) error {
	resp, err := get(a.URL, 10*time.Minute)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	file, err := os.OpenFile(dest, os.O_CREATE|os.O_EXCL|os.O_WRONLY, 0600)
	if err != nil {
		return err
	}
	h := sha256.New()
	n, err := io.Copy(io.MultiWriter(file, h, &progressWriter{path: progress, total: a.Size}), io.LimitReader(resp.Body, a.Size+1))
	closeErr := file.Close()
	if err != nil {
		return err
	}
	if closeErr != nil {
		return closeErr
	}
	if n != a.Size || "sha256:"+hex.EncodeToString(h.Sum(nil)) != a.Digest {
		return errors.New("Größe oder SHA-256-Prüfsumme stimmt nicht. Die Installation bleibt erhalten.")
	}
	return nil
}

// Das Windows-Paket enthält genau die eigenständige EXE. Beim Mac wird nur ein
// App-Bundle ausgepackt. Links, absolute Pfade und Überschreiben sind ausgeschlossen.
func unpack(archive, stage string, mac bool) error {
	z, err := zip.OpenReader(archive)
	if err != nil {
		return err
	}
	defer z.Close()
	var total uint64
	if len(z.File) > 8192 {
		return errors.New("Zu viele Dateien im Paket.")
	}
	for _, f := range z.File {
		name := strings.TrimSuffix(f.Name, "/")
		if name == "" || path.Clean(name) != name || !filepath.IsLocal(filepath.FromSlash(name)) || strings.ContainsAny(name, "\\:") {
			return errors.New("Ungültiger Archivpfad.")
		}
		if name == "HINWEISE.txt" {
			continue
		}
		if mac {
			if name != "Rallye3D.app" && !strings.HasPrefix(name, "Rallye3D.app/") {
				return errors.New("Unerwarteter Inhalt im App-Paket.")
			}
		} else if name != "Rallye3D.exe" {
			return errors.New("Unerwarteter Inhalt im Windows-Paket.")
		}
		dest := filepath.Join(stage, filepath.FromSlash(name))
		if f.FileInfo().IsDir() {
			if err := os.MkdirAll(dest, 0755); err != nil {
				return err
			}
			continue
		}
		if !f.Mode().IsRegular() || f.UncompressedSize64 > limit || total+f.UncompressedSize64 > limit {
			return errors.New("Ungültiges Dateiformat oder zu großes Archiv.")
		}
		total += f.UncompressedSize64
		if err := os.MkdirAll(filepath.Dir(dest), 0755); err != nil {
			return err
		}
		mode := os.FileMode(0644)
		if f.Mode()&0111 != 0 {
			mode = 0755
		}
		out, err := os.OpenFile(dest, os.O_CREATE|os.O_EXCL|os.O_WRONLY, mode)
		if err != nil {
			return err
		}
		src, err := f.Open()
		if err != nil {
			out.Close()
			return err
		}
		n, err := io.Copy(out, io.LimitReader(src, int64(f.UncompressedSize64)+1))
		src.Close()
		closeErr := out.Close()
		if err != nil {
			return err
		}
		if closeErr != nil {
			return closeErr
		}
		if n != int64(f.UncompressedSize64) {
			return errors.New("Unvollständige Archivdatei.")
		}
	}
	return nil
}

func validTarget(target string) error {
	if !filepath.IsAbs(target) || filepath.Clean(target) != target {
		return errors.New("Unbekannter Installationspfad.")
	}
	st, err := os.Lstat(target)
	if err != nil {
		return err
	}
	if runtime.GOOS == "darwin" && strings.HasSuffix(target, ".app") && st.IsDir() {
		return nil
	}
	if runtime.GOOS == "windows" && strings.EqualFold(filepath.Ext(target), ".exe") && st.Mode().IsRegular() {
		return nil
	}
	return errors.New("Bitte das Spiel zuerst vollständig entpacken.")
}

func candidate(stage string) string {
	if runtime.GOOS == "darwin" {
		return filepath.Join(stage, "Rallye3D.app")
	}
	return filepath.Join(stage, "Rallye3D.exe")
}

func prepare(current, desired, target, progress string) (string, error) {
	if err := validTarget(target); err != nil {
		return "", err
	}
	o, err := latest(current)
	if err != nil {
		return "", err
	}
	if o.Version != desired || !newer(desired, current) {
		return "", errors.New("Das Release-Angebot hat sich geändert. Bitte erneut prüfen.")
	}
	stage, err := os.MkdirTemp(filepath.Dir(target), ".rallye-update-")
	if err != nil {
		return "", errors.New("Der Spielordner ist schreibgeschützt. Bitte das Spiel in einen eigenen beschreibbaren Ordner verschieben.")
	}
	success := false
	defer func() {
		if !success {
			os.RemoveAll(stage)
		}
	}()
	archive := filepath.Join(stage, "download.zip")
	if err = download(o.Package, archive, progress); err != nil {
		return "", err
	}
	if err = unpack(archive, stage, runtime.GOOS == "darwin"); err != nil {
		return "", err
	}
	if err = validateBinary(candidate(stage)); err != nil {
		return "", err
	}
	if err = os.Remove(archive); err != nil {
		return "", err
	}
	success = true
	return stage, nil
}

func apply(target, stage string, pid int, report, ready string) error {
	if err := validTarget(target); err != nil {
		return err
	}
	info, err := os.Lstat(stage)
	if err != nil || !info.IsDir() || filepath.Dir(stage) != filepath.Dir(target) || !strings.HasPrefix(filepath.Base(stage), ".rallye-update-") {
		return errors.New("Ungültiges Installationsverzeichnis.")
	}
	next := candidate(stage)
	if err := validateBinary(next); err != nil {
		return err
	}
	if err := os.WriteFile(ready, []byte("bereit"), 0600); err != nil {
		return err
	}
	if err := waitParent(pid); err != nil {
		return err
	}
	backup := filepath.Join(stage, "vorher")
	// Windows gibt die Datei manchmal erst kurz nach Prozessende vollständig frei.
	until := time.Now().Add(8 * time.Second)
	for {
		err = os.Rename(target, backup)
		if err == nil || time.Now().After(until) {
			break
		}
		time.Sleep(150 * time.Millisecond)
	}
	if err == nil {
		err = os.Rename(next, target)
		if err == nil {
			err = launch(target)
			if err == nil {
				os.RemoveAll(stage)
				return nil
			}
			if moveErr := os.Rename(target, next); moveErr != nil {
				return fmt.Errorf("Neustart fehlgeschlagen. Sicherung: %s", backup)
			}
		}
		if rollback := os.Rename(backup, target); rollback != nil {
			return fmt.Errorf("Wiederherstellung fehlgeschlagen. Sicherung: %s", backup)
		}
	}
	msg := "Update fehlgeschlagen. Die bisherige Version wurde beibehalten."
	os.WriteFile(report, []byte(msg), 0600)
	launch(target)
	return errors.New(msg)
}

func run(args []string) (string, error) {
	if len(args) == 2 && args[0] == "check" && versionPattern.MatchString(args[1]) {
		o, err := latest(args[1])
		return o.Version, err
	}
	if len(args) == 5 && args[0] == "prepare" {
		return prepare(args[1], args[2], filepath.FromSlash(args[3]), args[4])
	}
	if len(args) == 6 && args[0] == "apply" {
		pid, err := strconv.Atoi(args[3])
		if err != nil || pid <= 0 {
			return "", errors.New("Ungültiger Spielprozess.")
		}
		err = apply(filepath.FromSlash(args[1]), args[2], pid, args[4], args[5])
		if err != nil {
			os.WriteFile(args[4], []byte(err.Error()), 0600)
		}
		return "", err
	}
	return "", errors.New("Unbekannter Updateauftrag.")
}

func main() {
	args := os.Args[1:]
	if len(args) >= 3 && args[0] == "--reply" {
		file := args[1]
		out, err := run(args[2:])
		result := map[string]string{"value": out}
		if err != nil {
			result["error"] = err.Error()
		}
		data, _ := json.Marshal(result)
		if os.WriteFile(file+".part", data, 0600) != nil || os.Rename(file+".part", file) != nil {
			os.Exit(1)
		}
		return
	}
	out, err := run(args)
	if err != nil {
		fmt.Fprintln(os.Stdout, err)
		os.Exit(1)
	}
	fmt.Fprintln(os.Stdout, out)
}
