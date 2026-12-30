package imagestore

import (
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"syscall"

	"github.com/google/go-containerregistry/pkg/name"
	v1 "github.com/google/go-containerregistry/pkg/v1"
)

// Remove forgets one reference. Its blobs can still be reachable through
// other references or in use by an unpack that has already begun.
func (s Store) Remove(reference string) (Entry, error) {
	ref, err := name.ParseReference(reference)
	if err != nil {
		return Entry{}, err
	}
	if err := s.checkDirectory(); errors.Is(err, os.ErrNotExist) {
		return Entry{}, notFound(ref)
	} else if err != nil {
		return Entry{}, err
	}
	lock, err := s.lock(".lock", syscall.LOCK_EX)
	if err != nil {
		return Entry{}, err
	}
	defer lock.Close()
	index, err := s.index()
	if err != nil {
		return Entry{}, err
	}
	slot := slices.IndexFunc(index.Manifests, func(item v1.Descriptor) bool {
		return item.Annotations[referenceAnnotation] == ref.Name()
	})
	if slot < 0 {
		return Entry{}, notFound(ref)
	}
	removed := entryFor(index.Manifests[slot])
	index.Manifests = slices.Delete(index.Manifests, slot, slot+1)
	if err := s.writeIndex(index); err != nil {
		return Entry{}, err
	}
	return removed, nil
}

type Pruned struct {
	Blobs int   `json:"blobs"`
	Bytes int64 `json:"bytes"`
}

// Prune sweeps unreferenced blobs after all active image readers finish.
// Compute the entire set of reachable blobs before deleting any file.
func (s Store) Prune() (Pruned, error) {
	result := Pruned{}
	if err := s.checkDirectory(); errors.Is(err, os.ErrNotExist) {
		return result, nil
	} else if err != nil {
		return result, err
	}
	lease, err := s.lock(".lease", syscall.LOCK_EX)
	if err != nil {
		return result, err
	}
	defer lease.Close()
	lock, err := s.lock(".lock", syscall.LOCK_EX)
	if err != nil {
		return result, err
	}
	defer lock.Close()

	reachable, err := s.reachable()
	if err != nil {
		return result, fmt.Errorf("cannot determine reachable image blobs: %w", err)
	}
	directory := filepath.Join(s.Path, "blobs", "sha256")
	files, err := os.ReadDir(directory)
	if errors.Is(err, os.ErrNotExist) {
		return result, nil
	}
	if err != nil {
		return result, err
	}
	for _, file := range files {
		_, err := v1.NewHash("sha256:" + file.Name())
		if err != nil && !strings.HasPrefix(file.Name(), ".ark-write-") {
			continue
		}
		if _, keep := reachable[file.Name()]; keep || !file.Type().IsRegular() {
			continue
		}
		info, err := file.Info()
		if err != nil {
			return result, err
		}
		if err := os.Remove(filepath.Join(directory, file.Name())); err != nil {
			return result, err
		}
		result.Blobs++
		result.Bytes += info.Size()
	}
	return result, nil
}

func (s Store) reachable() (map[string]struct{}, error) {
	index, err := s.index()
	if err != nil {
		return nil, err
	}
	reachable := make(map[string]struct{})
	checked := make(map[v1.Hash]struct{})
	for _, descriptor := range index.Manifests {
		if _, exists := checked[descriptor.Digest]; exists {
			continue
		}
		manifest, err := s.storedManifest(descriptor)
		if err != nil {
			return nil, err
		}
		for _, blob := range append(manifest.Layers, descriptor, manifest.Config) {
			if _, err := blobName(blob); err != nil {
				return nil, err
			}
			reachable[blob.Digest.Hex] = struct{}{}
		}
		checked[descriptor.Digest] = struct{}{}
	}
	return reachable, nil
}
