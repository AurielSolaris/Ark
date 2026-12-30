package imagestore

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"runtime"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/google/go-containerregistry/pkg/name"
	v1 "github.com/google/go-containerregistry/pkg/v1"
	"github.com/google/go-containerregistry/pkg/v1/empty"
	"github.com/google/go-containerregistry/pkg/v1/mutate"
	"github.com/google/go-containerregistry/pkg/v1/static"
	"github.com/google/go-containerregistry/pkg/v1/types"
)

func testImage(t *testing.T, arch, command string) v1.Image {
	t.Helper()
	layer := static.NewLayer([]byte("test layer bytes"), types.OCILayer)
	img, err := mutate.AppendLayers(empty.Image, layer)
	if err != nil {
		t.Fatal(err)
	}
	config, err := img.ConfigFile()
	if err != nil {
		t.Fatal(err)
	}
	img, err = mutate.ConfigFile(img, &v1.ConfigFile{
		OS: "linux", Architecture: arch,
		Config: v1.Config{Cmd: []string{command}}, RootFS: config.RootFS,
	})
	if err != nil {
		t.Fatal(err)
	}
	return img
}

type countingImage struct {
	v1.Image
	layerReads atomic.Int64
	corrupt    bool
}

func (i *countingImage) LayerByDigest(digest v1.Hash) (v1.Layer, error) {
	i.layerReads.Add(1)
	layer, err := i.Image.LayerByDigest(digest)
	if err != nil || !i.corrupt {
		return layer, err
	}
	return corruptLayer{layer}, nil
}

type corruptLayer struct{ v1.Layer }

func (layer corruptLayer) Compressed() (io.ReadCloser, error) {
	size, err := layer.Size()
	return io.NopCloser(bytes.NewReader(make([]byte, size))), err
}

func TestPinnedReuseDeduplicatesAndRepairsBlobs(t *testing.T) {
	ctx := context.Background()
	store := Store{Path: filepath.Join(t.TempDir(), "oci")}
	image := &countingImage{Image: testImage(t, runtime.GOARCH, "/probe")}
	digest, err := image.Digest()
	if err != nil {
		t.Fatal(err)
	}
	pinned, err := name.NewDigest("example.com/team/tool@" + digest.String())
	if err != nil {
		t.Fatal(err)
	}
	tag, err := name.NewTag("example.com/team/tool:latest")
	if err != nil {
		t.Fatal(err)
	}
	online := func(context.Context, string) (v1.Image, error) { return image, nil }
	var pullAttempts atomic.Int64
	offline := func(context.Context, string) (v1.Image, error) {
		pullAttempts.Add(1)
		return nil, errors.New("offline")
	}
	if _, err := store.resolve(ctx, pinned, PullMissing, online); err != nil {
		t.Fatal(err)
	}
	got, err := store.resolve(ctx, pinned, PullMissing, offline)
	if err != nil || pullAttempts.Load() != 0 || len(got.Config.Cmd) != 1 || got.Config.Cmd[0] != "/probe" {
		t.Fatalf("offline result: %+v, error: %v, pulls: %d", got.Config.Cmd, err, pullAttempts.Load())
	}
	if _, err := store.resolve(ctx, tag, PullMissing, online); err != nil {
		t.Fatal(err)
	}
	if _, err := store.resolve(ctx, tag, PullMissing, offline); err == nil || pullAttempts.Load() != 1 {
		t.Fatalf("mutable tag served offline: %v", err)
	}
	entries, err := store.List()
	if err != nil || len(entries) != 2 || entries[0].Digest != entries[1].Digest || image.layerReads.Load() != 1 {
		t.Fatalf("list: %+v, error: %v, layer reads: %d", entries, err, image.layerReads.Load())
	}
	details, err := store.Inspect(tag.Name())
	if err != nil || len(details.Layers) != 1 {
		t.Fatalf("inspect: %+v, error: %v", details, err)
	}
	blob := filepath.Join(store.Path, "blobs", "sha256", got.Manifest.Layers[0].Digest.Encoded())
	if err := os.WriteFile(blob, make([]byte, got.Manifest.Layers[0].Size), 0o600); err != nil {
		t.Fatal(err)
	}
	if _, err := store.resolve(ctx, pinned, PullMissing, offline); err == nil {
		t.Fatal("accepted corrupt warm blob")
	}
	if _, err := store.resolve(ctx, pinned, PullMissing, online); err != nil || image.layerReads.Load() != 2 {
		t.Fatalf("repair error: %v, layer reads: %d", err, image.layerReads.Load())
	}
	if _, err := store.resolve(ctx, pinned, PullMissing, offline); err != nil {
		t.Fatal(err)
	}
	info, err := os.Stat(store.Path)
	if err != nil {
		t.Fatal(err)
	}
	if info.Mode().Perm() != 0o700 {
		t.Fatalf("image store mode: %#o", info.Mode().Perm())
	}
}

func TestResolveDoesNotPublishBadImages(t *testing.T) {
	for _, test := range []struct {
		name    string
		arch    string
		corrupt bool
	}{{"wrong-platform", "not-a-platform", false}, {"bad-layer-digest", runtime.GOARCH, true}} {
		t.Run(test.name, func(t *testing.T) {
			store := Store{Path: filepath.Join(t.TempDir(), "oci")}
			image := &countingImage{Image: testImage(t, test.arch, "/probe"), corrupt: test.corrupt}
			tag, err := name.NewTag("example.com/team/tool:latest")
			if err != nil {
				t.Fatal(err)
			}
			if _, err := store.resolve(context.Background(), tag, PullMissing,
				func(context.Context, string) (v1.Image, error) { return image, nil }); err == nil {
				t.Fatal("published invalid image")
			}
			entries, err := store.List()
			if err != nil || len(entries) != 0 {
				t.Fatalf("list: %+v, error: %v", entries, err)
			}
			blobs, err := filepath.Glob(filepath.Join(store.Path, "blobs", "sha256", "*"))
			if err != nil || len(blobs) != 0 {
				t.Fatalf("left blobs after failed write: %v, error: %v", blobs, err)
			}
		})
	}
}

func TestConcurrentPullsPublishBothReferences(t *testing.T) {
	store := Store{Path: filepath.Join(t.TempDir(), "oci")}
	image := &countingImage{Image: testImage(t, runtime.GOARCH, "/probe")}
	online := func(context.Context, string) (v1.Image, error) { return image, nil }
	var group sync.WaitGroup
	for _, reference := range []string{"example.com/team/tool:a", "example.com/team/tool:b"} {
		tag, err := name.NewTag(reference)
		if err != nil {
			t.Fatal(err)
		}
		group.Go(func() {
			if _, err := store.resolve(context.Background(), tag, PullMissing, online); err != nil {
				t.Error(err)
			}
		})
	}
	group.Wait()
	entries, err := store.List()
	if err != nil || len(entries) != 2 || image.layerReads.Load() != 1 {
		t.Fatalf("list: %+v, error: %v, layer reads: %d", entries, err, image.layerReads.Load())
	}
}

func TestRemoveAndPruneKeepSharedBlobs(t *testing.T) {
	store := Store{Path: filepath.Join(t.TempDir(), "oci")}
	images := map[string]v1.Image{
		"example.com/team/tool:a": testImage(t, runtime.GOARCH, "/first"),
		"example.com/team/tool:b": testImage(t, runtime.GOARCH, "/second"),
	}
	for ref := range images {
		tag, err := name.NewTag(ref)
		if err != nil {
			t.Fatal(err)
		}
		if _, err := store.resolve(context.Background(), tag, PullMissing,
			func(_ context.Context, ref string) (v1.Image, error) { return images[ref], nil }); err != nil {
			t.Fatal(err)
		}
	}
	entry, err := store.Remove("example.com/team/tool:a")
	if err != nil || entry.Reference != "example.com/team/tool:a" {
		t.Fatalf("remove: %+v, error: %v", entry, err)
	}
	pruned, err := store.Prune()
	if err != nil || pruned.Blobs != 2 || pruned.Bytes <= 0 {
		t.Fatalf("prune should remove first manifest and config, not the shared layer: %+v, error: %v", pruned, err)
	}
	if _, err := store.Inspect("example.com/team/tool:b"); err != nil {
		t.Fatal(err)
	}
	layers, err := images["example.com/team/tool:b"].Layers()
	if err != nil {
		t.Fatal(err)
	}
	digest, err := layers[0].Digest()
	if err != nil {
		t.Fatal(err)
	}
	if _, err := os.Stat(filepath.Join(store.Path, "blobs", "sha256", digest.Hex)); err != nil {
		t.Fatal(err)
	}
	if _, err := store.Remove("example.com/team/tool:b"); err != nil {
		t.Fatal(err)
	}
	pruned, err = store.Prune()
	if err != nil || pruned.Blobs != 3 || pruned.Bytes <= 0 {
		t.Fatalf("prune should remove all remaining blobs: %+v, error: %v", pruned, err)
	}
	pruned, err = store.Prune()
	if err != nil || pruned != (Pruned{}) {
		t.Fatalf("expected empty second prune: %+v, error: %v", pruned, err)
	}
}

func TestPrunePreservesBlobsWhenReferencedManifestIsCorrupt(t *testing.T) {
	store := Store{Path: filepath.Join(t.TempDir(), "oci")}
	image := testImage(t, runtime.GOARCH, "/probe")
	tag, err := name.NewTag("example.com/team/tool:tag")
	if err != nil {
		t.Fatal(err)
	}
	if _, err := store.resolve(context.Background(), tag, PullMissing,
		func(context.Context, string) (v1.Image, error) { return image, nil }); err != nil {
		t.Fatal(err)
	}
	digest, err := image.Digest()
	if err != nil {
		t.Fatal(err)
	}
	directory := filepath.Join(store.Path, "blobs", "sha256")
	if err := os.WriteFile(filepath.Join(directory, digest.Hex), []byte("{}"), 0o600); err != nil {
		t.Fatal(err)
	}
	orphan := filepath.Join(directory, ".ark-write-abandoned")
	if err := os.WriteFile(orphan, []byte("partial"), 0o600); err != nil {
		t.Fatal(err)
	}
	if result, err := store.Prune(); err == nil || result.Blobs != 0 {
		t.Fatalf("pruned despite malformed manifest: %+v, %v", result, err)
	}
	if _, err := os.Stat(orphan); err != nil {
		t.Fatal(err)
	}
}

func TestPruneWaitsForAnActiveImageReader(t *testing.T) {
	store := Store{Path: filepath.Join(t.TempDir(), "oci")}
	image := testImage(t, runtime.GOARCH, "/probe")
	digest, err := image.Digest()
	if err != nil {
		t.Fatal(err)
	}
	reference := "example.invalid/team/tool@" + digest.String()
	pin, err := name.NewDigest(reference)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := store.resolve(context.Background(), pin, PullMissing,
		func(context.Context, string) (v1.Image, error) { return image, nil }); err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
	defer cancel()
	ready, release := make(chan struct{}), make(chan struct{})
	resume := sync.OnceFunc(func() { close(release) })
	defer resume()
	useErr := make(chan error, 1)
	go func() {
		useErr <- store.WithImage(ctx, reference, PullMissing, func(Image) error {
			close(ready)
			<-release
			return nil
		})
	}()
	select {
	case <-ready:
	case err := <-useErr:
		t.Fatalf("could not acquire image lease: %v", err)
	}
	if _, err := store.Remove(reference); err != nil {
		t.Fatal(err)
	}
	pruned := make(chan error, 1)
	go func() {
		result, err := store.Prune()
		if err == nil && result.Blobs != 3 {
			err = fmt.Errorf("pruned %d blobs, want 3", result.Blobs)
		}
		pruned <- err
	}()
	select {
	case err := <-pruned:
		t.Fatalf("prune finished during a live read lease: %v", err)
	case <-time.After(75 * time.Millisecond):
	}
	resume()
	if err := <-useErr; err != nil {
		t.Fatal(err)
	}
	if err := <-pruned; err != nil {
		t.Fatal(err)
	}
}

func TestPullPoliciesForTags(t *testing.T) {
	ctx := context.Background()
	store := Store{Path: filepath.Join(t.TempDir(), "oci")}
	img := testImage(t, runtime.GOARCH, "/probe")
	tag, err := name.NewTag("example.com/team/tool:1")
	if err != nil {
		t.Fatal(err)
	}
	var pulls int
	fetch := func(context.Context, string) (v1.Image, error) {
		pulls++
		return img, nil
	}
	if _, err := store.resolve(ctx, tag, PullNever, fetch); err == nil || pulls != 0 {
		t.Fatalf("never pulled a missing tag: pulls=%d, error=%v", pulls, err)
	}
	for _, step := range []struct {
		policy PullPolicy
		pulls  int
	}{{PullMissing, 1}, {PullMissing, 1}, {PullNever, 1}, {PullAlways, 2}} {
		if _, err := store.resolve(ctx, tag, step.policy, fetch); err != nil || pulls != step.pulls {
			t.Fatalf("policy %d: pulls=%d, want=%d, error=%v", step.policy, pulls, step.pulls, err)
		}
	}
}
