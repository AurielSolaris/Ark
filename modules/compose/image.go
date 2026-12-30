package main

import (
	"context"
	"fmt"
	"maps"
	"os"
	"path/filepath"
	"slices"
	"strings"

	"github.com/AurielSolaris/Ark/modules/compose/imagestore"
	"github.com/compose-spec/compose-go/v2/types"
	v1 "github.com/google/go-containerregistry/pkg/v1"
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

type preparedWorkload struct {
	processConfig
	Project string `json:"project"`
	Service string `json:"service"`
	Image   string `json:"image"`
	Digest  string `json:"digest"`
}

func prepare(ctx context.Context, filename, name, directory string) (preparedWorkload, error) {
	service, err := readRunService(ctx, filename, name)
	if err != nil {
		return preparedWorkload{}, err
	}
	return prepareService(ctx, service, directory)
}

func prepareImage(ctx context.Context, image, directory string, command []string) (preparedWorkload, error) {
	service := runService{image: image, pullPolicy: imagestore.PullMissing}
	if len(command) > 0 {
		service.command = command
	}
	return prepareService(ctx, service, directory)
}

func prepareService(ctx context.Context, service runService, directory string) (preparedWorkload, error) {
	store, err := imagestore.Default()
	if err != nil {
		return preparedWorkload{}, err
	}
	var workload preparedWorkload
	err = store.WithImage(ctx, service.image, service.pullPolicy, func(image imagestore.Image) error {
		settings, err := processFor(service, image.Config)
		if err != nil {
			return err
		}
		workload = preparedWorkload{processConfig: settings, Project: service.project, Service: service.name,
			Image: service.image, Digest: image.Digest.String()}
		return unpack(ctx, store.Path, directory, image.Manifest)
	})
	return workload, err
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
	if len(service.env) > 0 {
		merged := types.NewMappingWithEquals(env).OverrideBy(service.env)
		env = make([]string, 0, len(merged))
		for _, key := range slices.Sorted(maps.Keys(merged)) {
			if value := merged[key]; value != nil {
				env = append(env, key+"="+*value)
			}
		}
	}
	return processConfig{Args: args, Env: env, Cwd: cwd}, nil
}

func unpack(ctx context.Context, contents, directory string, manifest ispec.Manifest) error {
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
