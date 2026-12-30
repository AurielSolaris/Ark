package main

import (
	"context"
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"runtime"
	"slices"
	"strings"

	"github.com/google/go-containerregistry/pkg/authn"
	"github.com/google/go-containerregistry/pkg/crane"
	v1 "github.com/google/go-containerregistry/pkg/v1"
	"github.com/google/go-containerregistry/pkg/v1/empty"
	"github.com/google/go-containerregistry/pkg/v1/layout"
	v1types "github.com/google/go-containerregistry/pkg/v1/types"
	ispec "github.com/opencontainers/image-spec/specs-go/v1"
	rspec "github.com/opencontainers/runtime-spec/specs-go"
	"github.com/opencontainers/umoci"
	"github.com/opencontainers/umoci/oci/layer"
)

type processConfig struct {
	Args []string `json:"args"`
	Env  []string `json:"env"`
	Cwd  string   `json:"cwd"`
}

func prepare(ctx context.Context, filename, name, directory string) (processConfig, error) {
	service, err := readRunService(ctx, filename, name)
	if err != nil {
		return processConfig{}, err
	}
	image, err := crane.Pull(service.image, crane.WithContext(ctx),
		crane.WithAuth(authn.Anonymous), crane.WithPlatform(&v1.Platform{OS: "linux", Architecture: runtime.GOARCH}))
	if err != nil {
		return processConfig{}, err
	}
	info, err := image.ConfigFile()
	if err != nil {
		return processConfig{}, err
	}
	if info.OS != "linux" || info.Architecture != runtime.GOARCH {
		return processConfig{}, fmt.Errorf("image platform %s/%s does not match linux/%s", info.OS, info.Architecture, runtime.GOARCH)
	}
	process, err := processFor(service, info.Config)
	if err != nil {
		return processConfig{}, err
	}
	if err := unpack(ctx, image, directory); err != nil {
		return processConfig{}, err
	}
	return process, nil
}

func processFor(service runService, config v1.Config) (processConfig, error) {
	switch config.User {
	case "", "0", "0:0", "root", "root:root":
	default:
		return processConfig{}, fmt.Errorf("image user %q is outside the single-user mapping", config.User)
	}
	entrypoint, command := config.Entrypoint, config.Cmd
	if service.entrypoint != nil {
		entrypoint, command = service.entrypoint, nil
	}
	if service.command != nil {
		command = service.command
	}
	args := append(append([]string{}, entrypoint...), command...)
	if len(args) == 0 {
		return processConfig{}, fmt.Errorf("image and Compose service specify no command")
	}
	cwd := config.WorkingDir
	if cwd == "" {
		cwd = "/"
	}
	env := config.Env
	if !slices.ContainsFunc(env, func(value string) bool { return strings.HasPrefix(value, "PATH=") }) {
		env = append([]string{"PATH=/usr/local/bin:/usr/bin:/bin"}, env...)
	}
	return processConfig{Args: args, Env: env, Cwd: cwd}, nil
}

func unpack(ctx context.Context, image v1.Image, directory string) error {
	raw, err := image.RawManifest()
	if err != nil {
		return err
	}
	var manifest ispec.Manifest
	if err := json.Unmarshal(raw, &manifest); err != nil {
		return err
	}
	// Docker's config and gzip layers use different descriptor media types
	// for the same blob formats. Keep their verified digests and payloads.
	if manifest.Config.MediaType == string(v1types.DockerConfigJSON) {
		manifest.Config.MediaType = ispec.MediaTypeImageConfig
	}
	for i := range manifest.Layers {
		if manifest.Layers[i].MediaType == string(v1types.DockerLayer) {
			manifest.Layers[i].MediaType = ispec.MediaTypeImageLayerGzip
		}
	}
	contents := filepath.Join(directory, "image")
	store, err := layout.Write(contents, empty.Index)
	if err != nil {
		return err
	}
	if err := store.WriteImage(image); err != nil {
		return err
	}
	engine, err := umoci.OpenLayout(contents)
	if err != nil {
		return err
	}
	defer engine.Close()
	options := layer.UnpackOptions{OnDiskFormat: layer.DirRootfs{MapOptions: layer.MapOptions{
		Rootless:    true,
		UIDMappings: []rspec.LinuxIDMapping{{ContainerID: 0, HostID: uint32(os.Geteuid()), Size: 1}},
		GIDMappings: []rspec.LinuxIDMapping{{ContainerID: 0, HostID: uint32(os.Getegid()), Size: 1}},
	}}}
	return layer.UnpackRootfs(ctx, engine, filepath.Join(directory, "rootfs"), manifest, &options)
}
