// Build the Windows executable from the repository root:
// GOOS=windows GOARCH=amd64 CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o Update-MejiTools.exe updater/main.go
package main

import (
	"archive/zip"
	"bufio"
	"bytes"
	"errors"
	"flag"
	"fmt"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"time"
)

const archiveURL = "https://codeload.github.com/Mejikon/wow_addons/zip/refs/heads/main"
const addonName = "MejiTools"
const maxArchiveSize = 32 << 20

func main() {
	path := flag.String("path", "", "World of Warcraft or Retail AddOns folder")
	changePath := flag.Bool("change-path", false, "ask for a new installation path")
	noPause := flag.Bool("no-pause", false, "exit without waiting for Enter")
	flag.Parse()

	input := bufio.NewReader(os.Stdin)
	err := run(input, *path, *changePath)
	if err != nil {
		fmt.Fprintln(os.Stderr, "Update failed:", err)
	}
	if !*noPause {
		fmt.Print("Press Enter to close...")
		input.ReadString('\n')
	}
	if err != nil {
		os.Exit(1)
	}
}

func run(input *bufio.Reader, path string, changePath bool) error {
	configDir, err := os.UserConfigDir()
	if err != nil {
		return err
	}
	configFile := filepath.Join(configDir, "MejiTools", "addons-path.txt")
	if path == "" && !changePath {
		saved, err := os.ReadFile(configFile)
		if err != nil && !errors.Is(err, os.ErrNotExist) {
			return err
		}
		if addons, err := addonsPath(string(saved)); err == nil {
			path = addons
		}
	}
	if path == "" {
		fmt.Print("Enter your World of Warcraft or Retail AddOns folder: ")
		line, readErr := input.ReadString('\n')
		if readErr != nil && line == "" {
			return readErr
		}
		path = line
	}
	addons, err := addonsPath(path)
	if err != nil {
		return err
	}
	if err := savePath(configFile, addons); err != nil {
		return fmt.Errorf("save AddOns path: %w", err)
	}

	// A fixed staging directory prevents concurrent replacements. Keep it
	// beside AddOns so swaps and rollback stay on the same filesystem.
	staging := filepath.Join(filepath.Dir(addons), "MejiTools-update")
	if err := os.Mkdir(staging, 0700); err != nil {
		return fmt.Errorf("create staging directory %s: %w", staging, err)
	}
	preserve := false
	defer func() {
		if !preserve {
			if err := os.RemoveAll(staging); err != nil {
				fmt.Fprintln(os.Stderr, "Could not remove staging directory:", err)
			}
		}
	}()

	fmt.Println("Downloading MejiTools from GitHub...")
	data, err := downloadArchive()
	if err != nil {
		return err
	}
	source := filepath.Join(staging, "downloaded")
	if err := unpackAddon(data, source); err != nil {
		return err
	}

	installed := filepath.Join(addons, addonName)
	backup := filepath.Join(staging, "previous")
	preserve, err = installAddon(source, installed, backup)
	if err != nil {
		return err
	}
	fmt.Println("MejiTools installed:", installed)
	return nil
}

func addonsPath(path string) (string, error) {
	path = strings.Trim(strings.TrimSpace(path), "\"")
	if path == "" {
		return "", errors.New("no installation path was provided")
	}
	path, err := filepath.Abs(path)
	if err != nil {
		return "", err
	}
	retail := filepath.Join(path, "_retail_", "Interface", "AddOns")
	if strings.EqualFold(filepath.Base(path), "AddOns") &&
		strings.EqualFold(filepath.Base(filepath.Dir(path)), "Interface") &&
		strings.EqualFold(filepath.Base(filepath.Dir(filepath.Dir(path))), "_retail_") {
		retail = path
	}
	if info, err := os.Stat(retail); err != nil || !info.IsDir() {
		return "", fmt.Errorf("Retail AddOns folder not found: %s", retail)
	}
	return retail, nil
}

func savePath(path, addons string) error {
	dir := filepath.Dir(path)
	if err := os.MkdirAll(dir, 0700); err != nil {
		return err
	}
	temp, err := os.CreateTemp(dir, "addons-path-*")
	if err != nil {
		return err
	}
	defer os.Remove(temp.Name())
	_, writeErr := temp.WriteString(addons + "\n")
	if err := errors.Join(writeErr, temp.Close()); err != nil {
		return err
	}
	return os.Rename(temp.Name(), path)
}

func downloadArchive() ([]byte, error) {
	client := http.Client{Timeout: time.Minute}
	response, err := client.Get(archiveURL)
	if err != nil {
		return nil, err
	}
	defer response.Body.Close()
	if response.StatusCode != http.StatusOK {
		return nil, fmt.Errorf("GitHub download returned %s", response.Status)
	}
	data, err := io.ReadAll(io.LimitReader(response.Body, maxArchiveSize+1))
	if len(data) > maxArchiveSize {
		return nil, errors.New("GitHub archive is too large")
	}
	return data, err
}

func unpackAddon(data []byte, target string) error {
	archive, err := zip.NewReader(bytes.NewReader(data), int64(len(data)))
	if err != nil {
		return err
	}
	const prefix = "wow_addons-main/MejiTools/"
	var expandedSize uint64
	for _, entry := range archive.File {
		name, found := strings.CutPrefix(entry.Name, prefix)
		if !found || name == "" || entry.FileInfo().IsDir() {
			continue
		}
		if !entry.Mode().IsRegular() {
			return fmt.Errorf("unsupported file in addon archive: %s", name)
		}
		local, err := filepath.Localize(name)
		if err != nil {
			return fmt.Errorf("invalid addon archive path: %q", name)
		}
		if entry.UncompressedSize64 > maxArchiveSize-expandedSize {
			return errors.New("expanded addon is too large")
		}
		expandedSize += entry.UncompressedSize64
		if err := extractFile(entry, filepath.Join(target, local)); err != nil {
			return err
		}
	}
	manifest, err := os.ReadFile(filepath.Join(target, addonName+".toc"))
	if err != nil {
		return fmt.Errorf("downloaded archive is missing MejiTools.toc: %w", err)
	}
	for _, line := range strings.Split(string(manifest), "\n") {
		entry := strings.TrimSpace(strings.TrimPrefix(line, "\uFEFF"))
		if entry == "" || strings.HasPrefix(entry, "#") {
			continue
		}
		local, err := filepath.Localize(strings.ReplaceAll(entry, "\\", "/"))
		if err != nil {
			return fmt.Errorf("invalid manifest path: %q", entry)
		}
		if info, err := os.Stat(filepath.Join(target, local)); err != nil || !info.Mode().IsRegular() {
			return fmt.Errorf("downloaded addon is missing manifest file: %s", entry)
		}
	}
	return nil
}

func extractFile(entry *zip.File, target string) error {
	if err := os.MkdirAll(filepath.Dir(target), 0700); err != nil {
		return err
	}
	source, err := entry.Open()
	if err != nil {
		return err
	}
	defer source.Close()
	file, err := os.OpenFile(target, os.O_WRONLY|os.O_CREATE|os.O_EXCL, 0644)
	if err != nil {
		return err
	}
	_, copyErr := io.Copy(file, source)
	return errors.Join(copyErr, file.Close())
}

func installAddon(source, installed, backup string) (preserveBackup bool, err error) {
	info, err := os.Lstat(installed)
	if errors.Is(err, os.ErrNotExist) {
		return false, os.Rename(source, installed)
	}
	if err != nil {
		return false, err
	}
	if !info.IsDir() {
		return false, fmt.Errorf("expected a regular addon folder: %s", installed)
	}
	if err := os.Rename(installed, backup); err != nil {
		return false, err
	}
	if err := os.Rename(source, installed); err != nil {
		if restoreErr := os.Rename(backup, installed); restoreErr != nil {
			return true, fmt.Errorf("install failed (%v); restore failed (%v); previous version is at %s", err, restoreErr, backup)
		}
		return false, err
	}
	return false, nil
}
