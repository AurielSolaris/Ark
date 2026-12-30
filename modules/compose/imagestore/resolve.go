package imagestore

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"path/filepath"
	"runtime"
	"slices"
	"strings"
	"syscall"

	"github.com/google/go-containerregistry/pkg/authn"
	"github.com/google/go-containerregistry/pkg/crane"
	"github.com/google/go-containerregistry/pkg/name"
	v1 "github.com/google/go-containerregistry/pkg/v1"
	"github.com/google/go-containerregistry/pkg/v1/layout"
	"github.com/google/go-containerregistry/pkg/v1/partial"
	ispec "github.com/opencontainers/image-spec/specs-go/v1"
	"golang.org/x/sync/errgroup"
)

type PullPolicy int

const (
	PullMissing PullPolicy = iota
	PullAlways
	PullNever
)

type Image struct {
	Digest   v1.Hash
	Config   v1.Config
	Manifest ispec.Manifest
}

func pull(ctx context.Context, ref string) (v1.Image, error) {
	return crane.Pull(ref, crane.WithContext(ctx), crane.WithAuth(authn.Anonymous),
		crane.WithPlatform(&v1.Platform{OS: "linux", Architecture: runtime.GOARCH}))
}

func (s Store) resolve(ctx context.Context, ref name.Reference, policy PullPolicy, fetch func(context.Context, string) (v1.Image, error)) (Image, error) {
	lock, err := s.lock(".lock", syscall.LOCK_EX)
	if err != nil {
		return Image{}, err
	}
	defer lock.Close()
	index, err := s.index()
	if err != nil {
		return Image{}, err
	}
	slot := slices.IndexFunc(index.Manifests, func(item v1.Descriptor) bool {
		return item.Annotations[referenceAnnotation] == ref.Name()
	})
	var cacheErr error
	if useLocal := policy == PullNever || (policy == PullMissing && ref.Identifier() != "latest"); useLocal && slot >= 0 {
		descriptor := index.Manifests[slot]
		var image Image
		cached, err := layout.Path(s.Path).Image(descriptor.Digest)
		if err == nil {
			image, err = s.checkImage(ctx, cached, descriptor, false)
		}
		if err == nil {
			return image, nil
		}
		cacheErr = err
	}

	if policy == PullNever {
		if cacheErr != nil {
			return Image{}, fmt.Errorf("pull_policy never and cached image is unusable: %w", cacheErr)
		}
		return Image{}, fmt.Errorf("pull_policy never and no local image record; run with pull_policy missing to populate the store")
	}

	remote, err := fetch(ctx, ref.Name())
	if err != nil {
		if cacheErr != nil {
			return Image{}, fmt.Errorf("cached image is unusable (%v); registry fetch failed: %w", cacheErr, err)
		}
		return Image{}, err
	}
	descriptor, err := partial.Descriptor(remote)
	if err != nil {
		return Image{}, err
	}
	image, err := s.checkImage(ctx, remote, *descriptor, true)
	if err != nil {
		return Image{}, err
	}

	if slot >= 0 && index.Manifests[slot].Digest == descriptor.Digest {
		return image, nil
	}
	// An OCI layout index may refer to the same manifest with multiple aliases.
	// Preserve upstream manifest bytes and attach local metadata only to the index.
	descriptor.Annotations = map[string]string{referenceAnnotation: ref.Name()}
	descriptor.Platform = &v1.Platform{OS: "linux", Architecture: runtime.GOARCH}
	if slot >= 0 {
		index.Manifests[slot] = *descriptor
	} else {
		index.Manifests = append(index.Manifests, *descriptor)
	}
	slices.SortFunc(index.Manifests, func(a, b v1.Descriptor) int {
		return strings.Compare(a.Annotations[referenceAnnotation], b.Annotations[referenceAnnotation])
	})
	if err := writeAtomic(filepath.Join(s.Path, "oci-layout"), func(w io.Writer) error {
		_, err := io.WriteString(w, "{\"imageLayoutVersion\":\"1.0.0\"}\n")
		return err
	}); err != nil {
		return Image{}, err
	}
	if err := s.writeIndex(index); err != nil {
		return Image{}, err
	}
	return image, nil
}

func (s Store) checkImage(ctx context.Context, image v1.Image, descriptor v1.Descriptor, repair bool) (Image, error) {
	manifest, err := readManifest(image, descriptor)
	if err != nil {
		return Image{}, err
	}
	if _, err := blobName(manifest.Config); err != nil {
		return Image{}, err
	}
	for _, layer := range manifest.Layers {
		if _, err := blobName(layer); err != nil {
			return Image{}, err
		}
	}
	rawConfig, err := image.RawConfigFile()
	if err != nil {
		return Image{}, err
	}
	if err := checkBytes(manifest.Config, rawConfig); err != nil {
		return Image{}, err
	}
	config, err := v1.ParseConfigFile(bytes.NewReader(rawConfig))
	if err != nil {
		return Image{}, err
	}
	if config.OS != "linux" || config.Architecture != runtime.GOARCH {
		return Image{}, fmt.Errorf("image platform %s/%s does not match linux/%s", config.OS, config.Architecture, runtime.GOARCH)
	}

	group, layerContext := errgroup.WithContext(ctx)
	group.SetLimit(4)
	seen := make(map[v1.Hash]int64, len(manifest.Layers))
	for _, layer := range manifest.Layers {
		if size, known := seen[layer.Digest]; known {
			if size != layer.Size {
				return Image{}, fmt.Errorf("inconsistent sizes for layer %s", layer.Digest)
			}
			continue
		}
		seen[layer.Digest] = layer.Size
	}
	for hash, size := range seen {
		layer := v1.Descriptor{Digest: hash, Size: size}
		group.Go(func() error {
			var open func() (io.ReadCloser, error)
			if repair {
				open = func() (io.ReadCloser, error) {
					blob, err := image.LayerByDigest(layer.Digest)
					if err != nil {
						return nil, err
					}
					return blob.Compressed()
				}
			}
			if err := s.ensureBlob(layerContext, layer, open); err != nil {
				return fmt.Errorf("layer %s: %w", layer.Digest, err)
			}
			return nil
		})
	}
	if err := group.Wait(); err != nil {
		return Image{}, err
	}
	rawManifest, err := image.RawManifest()
	if err != nil {
		return Image{}, err
	}
	if repair {
		for _, blob := range []struct {
			desc v1.Descriptor
			data []byte
		}{{manifest.Config, rawConfig}, {descriptor, rawManifest}} {
			if err := s.ensureBlob(ctx, blob.desc, func() (io.ReadCloser, error) {
				return io.NopCloser(bytes.NewReader(blob.data)), nil
			}); err != nil {
				return Image{}, err
			}
		}
	}
	var ociManifest ispec.Manifest
	if err := json.Unmarshal(rawManifest, &ociManifest); err != nil {
		return Image{}, err
	}
	return Image{Digest: descriptor.Digest, Manifest: ociManifest, Config: config.Config}, nil
}

func readManifest(image v1.Image, descriptor v1.Descriptor) (*v1.Manifest, error) {
	if _, err := blobName(descriptor); err != nil {
		return nil, err
	}
	raw, err := image.RawManifest()
	if err != nil {
		return nil, err
	}
	if err := checkBytes(descriptor, raw); err != nil {
		return nil, err
	}
	return v1.ParseManifest(bytes.NewReader(raw))
}
