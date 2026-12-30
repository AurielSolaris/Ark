package imagestore

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"runtime"
	"syscall"

	"github.com/google/go-containerregistry/pkg/name"
	v1 "github.com/google/go-containerregistry/pkg/v1"
	"github.com/google/go-containerregistry/pkg/v1/types"
)

const referenceAnnotation = "io.ark.image.reference"

// Store keeps one OCI layout per user. The index tracks the last successful
// resolution of each explicit reference for the helper's native platform.
type Store struct {
	Path string
}

type Entry struct {
	Reference string `json:"reference"`
	Digest    string `json:"digest"`
	Platform  string `json:"platform"`
}

func Default() (Store, error) {
	base := os.Getenv("XDG_DATA_HOME")
	if !filepath.IsAbs(base) {
		home, err := os.UserHomeDir()
		if err != nil {
			return Store{}, err
		}
		if !filepath.IsAbs(home) {
			return Store{}, fmt.Errorf("HOME must be absolute to locate the image store")
		}
		base = filepath.Join(home, ".local", "share")
	}
	return Store{Path: filepath.Join(base, "ark", "images", "v1", "linux-"+runtime.GOARCH)}, nil
}

func (s Store) checkDirectory() error {
	info, err := os.Lstat(s.Path)
	if err != nil {
		return err
	}
	if !info.IsDir() || info.Mode().Perm()&0o077 != 0 || info.Sys().(*syscall.Stat_t).Uid != uint32(os.Geteuid()) {
		return fmt.Errorf("image store %s must be a private directory owned by the current user", s.Path)
	}
	return nil
}

func (s Store) lock(filename string, operation int) (*os.File, error) {
	if err := os.MkdirAll(s.Path, 0o700); err != nil {
		return nil, err
	}
	if err := s.checkDirectory(); err != nil {
		return nil, err
	}
	file, err := os.OpenFile(filepath.Join(s.Path, filename), os.O_CREATE|os.O_RDWR|syscall.O_NOFOLLOW, 0o600)
	if err != nil {
		return nil, err
	}
	for {
		err = syscall.Flock(int(file.Fd()), operation)
		if err != syscall.EINTR {
			break
		}
	}
	if err != nil {
		file.Close()
		return nil, err
	}
	return file, nil
}

func (s Store) index() (*v1.IndexManifest, error) {
	index := &v1.IndexManifest{SchemaVersion: 2, MediaType: types.OCIImageIndex, Manifests: []v1.Descriptor{}}
	raw, err := os.ReadFile(filepath.Join(s.Path, "index.json"))
	if errors.Is(err, os.ErrNotExist) {
		return index, nil
	}
	if err != nil {
		return nil, err
	}
	if err := json.Unmarshal(raw, index); err != nil {
		return nil, fmt.Errorf("read image store index: %w", err)
	}
	if index.SchemaVersion != 2 {
		return nil, fmt.Errorf("unsupported image store index schema %d", index.SchemaVersion)
	}
	return index, nil
}

func (s Store) writeIndex(index *v1.IndexManifest) error {
	return writeAtomic(filepath.Join(s.Path, "index.json"), func(w io.Writer) error {
		return json.NewEncoder(w).Encode(index)
	})
}

func entryFor(descriptor v1.Descriptor) Entry {
	return Entry{Reference: descriptor.Annotations[referenceAnnotation],
		Digest: descriptor.Digest.String(), Platform: "linux/" + runtime.GOARCH}
}

func (s Store) List() ([]Entry, error) {
	entries := []Entry{}
	if err := s.checkDirectory(); errors.Is(err, os.ErrNotExist) {
		return entries, nil
	} else if err != nil {
		return nil, err
	}
	index, err := s.index()
	if err != nil {
		return nil, err
	}
	for _, descriptor := range index.Manifests {
		entries = append(entries, entryFor(descriptor))
	}
	return entries, nil
}

// WithImage holds a read lease while the caller consumes a verified image.
// The pull policy determines when a verified local record can be used offline.
func (s Store) WithImage(ctx context.Context, reference string, policy PullPolicy, use func(Image) error) error {
	ref, err := name.ParseReference(reference)
	if err != nil {
		return err
	}
	lease, err := s.lock(".lease", syscall.LOCK_SH)
	if err != nil {
		return err
	}
	defer lease.Close()
	image, err := s.resolve(ctx, ref, policy, pull)
	if err != nil {
		return fmt.Errorf("resolve image %s: %w", ref.Name(), err)
	}
	return use(image)
}

type Details struct {
	Entry
	ManifestMediaType types.MediaType `json:"manifestMediaType"`
	ConfigDigest      string          `json:"configDigest"`
	Layers            []Layer         `json:"layers"`
}

type Layer struct {
	Digest          string `json:"digest"`
	CompressedBytes int64  `json:"compressedBytes"`
}

func (s Store) Inspect(reference string) (Details, error) {
	ref, err := name.ParseReference(reference)
	if err != nil {
		return Details{}, err
	}
	if err := s.checkDirectory(); errors.Is(err, os.ErrNotExist) {
		return Details{}, notFound(ref)
	} else if err != nil {
		return Details{}, err
	}
	lease, err := s.lock(".lease", syscall.LOCK_SH)
	if err != nil {
		return Details{}, err
	}
	defer lease.Close()
	index, err := s.index()
	if err != nil {
		return Details{}, err
	}
	for _, descriptor := range index.Manifests {
		if ref.Name() != descriptor.Annotations[referenceAnnotation] {
			continue
		}
		manifest, err := s.storedManifest(descriptor)
		if err != nil {
			return Details{}, err
		}
		details := Details{
			Entry:             entryFor(descriptor),
			ManifestMediaType: descriptor.MediaType, ConfigDigest: manifest.Config.Digest.String(),
			Layers: make([]Layer, 0, len(manifest.Layers)),
		}
		for _, layer := range manifest.Layers {
			details.Layers = append(details.Layers, Layer{Digest: layer.Digest.String(), CompressedBytes: layer.Size})
		}
		return details, nil
	}
	return Details{}, notFound(ref)
}

func notFound(ref name.Reference) error {
	return fmt.Errorf("image %s has no local record; run a Compose service using it first", ref.Name())
}

func (s Store) storedManifest(descriptor v1.Descriptor) (*v1.Manifest, error) {
	file, err := blobName(descriptor)
	if err != nil {
		return nil, err
	}
	raw, err := os.ReadFile(filepath.Join(s.Path, file))
	if err != nil {
		return nil, err
	}
	if err := checkBytes(descriptor, raw); err != nil {
		return nil, err
	}
	return v1.ParseManifest(bytes.NewReader(raw))
}
