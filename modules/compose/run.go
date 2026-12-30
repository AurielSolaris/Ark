package main

import (
	"context"
	"fmt"
	"maps"
	"path/filepath"
	"runtime"
	"slices"
	"strings"

	"github.com/AurielSolaris/Ark/modules/compose/imagestore"
	"github.com/compose-spec/compose-go/v2/consts"
	"github.com/compose-spec/compose-go/v2/loader"
	"github.com/compose-spec/compose-go/v2/types"
)

type runService struct {
	project    string
	name       string
	image      string
	command    types.ShellCommand
	entrypoint types.ShellCommand
	env        types.MappingWithEquals
	pullPolicy imagestore.PullPolicy
}

func readRunService(ctx context.Context, filename, name string) (runService, error) {
	options, err := projectOptions(filename)
	if err != nil {
		return runService{}, err
	}
	// Use the raw model to distinguish fields declared by the service from
	// defaults inserted during normalization. Pass the project environment
	// explicitly because this version's CLI LoadModel does not forward it.
	model, err := loader.LoadModelWithContext(ctx, types.ConfigDetails{
		WorkingDir:  options.WorkingDir,
		ConfigFiles: []types.ConfigFile{{Filename: options.ConfigPaths[0]}},
		Environment: options.Environment,
	}, func(load *loader.Options) {
		load.SkipNormalization = true
		load.SkipResolveEnvironment = true
		load.SkipResolveLabels = true
		if name := options.Environment[consts.ComposeProjectName]; name != "" {
			load.SetProjectName(name, true)
		} else {
			load.SetProjectName(loader.NormalizeProjectName(filepath.Base(options.WorkingDir)), false)
		}
	})
	if err != nil {
		return runService{}, err
	}
	services, _ := model["services"].(map[string]any)
	if name == "" {
		if len(services) != 1 {
			names := slices.Sorted(maps.Keys(services))
			if len(names) == 0 {
				return runService{}, fmt.Errorf("Compose project defines no runnable services")
			}
			return runService{}, fmt.Errorf("specify one service after the Compose file (available: %s)", strings.Join(names, ", "))
		}
		for serviceName := range services {
			name = serviceName
		}
	}
	fields, ok := services[name].(map[string]any)
	if !ok {
		return runService{}, fmt.Errorf("Compose service %q does not exist", name)
	}
	for _, key := range slices.Sorted(maps.Keys(fields)) {
		switch key {
		case "image", "command", "entrypoint", "platform", "environment", "pull_policy":
		default:
			if !strings.HasPrefix(key, "x-") {
				return runService{}, unsupportedServiceField(name, key)
			}
		}
	}
	image, _ := fields["image"].(string)
	if image == "" {
		return runService{}, fmt.Errorf("Compose service %q needs an image reference", name)
	}
	if platform, _ := fields["platform"].(string); platform != "" && platform != "linux/"+runtime.GOARCH {
		return runService{}, fmt.Errorf("Compose service %q platform %q does not match linux/%s; choose an image for this host", name, platform, runtime.GOARCH)
	}
	command, err := shellCommand(fields["command"])
	if err != nil {
		return runService{}, fmt.Errorf("Compose service %q command: %w", name, err)
	}
	entrypoint, err := shellCommand(fields["entrypoint"])
	if err != nil {
		return runService{}, fmt.Errorf("Compose service %q entrypoint: %w", name, err)
	}
	policy := imagestore.PullMissing
	switch fields["pull_policy"] {
	case nil, types.PullPolicyMissing, types.PullPolicyIfNotPresent:
	case types.PullPolicyAlways:
		policy = imagestore.PullAlways
	case types.PullPolicyNever:
		policy = imagestore.PullNever
	default:
		return runService{}, fmt.Errorf("Compose service %q pull_policy %q is unsupported; use missing, always, or never", name, fields["pull_policy"])
	}
	var env types.MappingWithEquals
	if value := fields["environment"]; value != nil {
		if err := env.DecodeMapstructure(value); err != nil {
			return runService{}, fmt.Errorf("Compose service %q environment: %w", name, err)
		}
		env.Resolve(func(key string) (string, bool) {
			value, ok := options.Environment[key]
			return value, ok
		})
		for key, value := range env {
			if key == "" || strings.ContainsAny(key, "=\x00") || (value != nil && strings.ContainsRune(*value, 0)) {
				return runService{}, fmt.Errorf("Compose service %q environment contains an invalid entry for %q", name, key)
			}
		}
	}
	return runService{project: options.Environment[consts.ComposeProjectName], name: name,
		image: image, command: command, entrypoint: entrypoint, env: env, pullPolicy: policy}, nil
}

func unsupportedServiceField(service, field string) error {
	hint := "Use a Compose service without that field or run the project in Docker Compose."
	switch field {
	case "build":
		hint = "Build and publish the image separately, then replace build with an image reference."
	case "env_file":
		hint = "Declare the variables in environment instead."
	case "volumes", "volumes_from", "tmpfs":
		hint = "Mounts are unavailable in the read-only foreground profile. Use an image with the required files built in."
	case "depends_on", "links":
		hint = "Ark runs one foreground service at a time. Select a standalone service or run the project in Docker Compose."
	case "ports", "network_mode", "networks":
		hint = "The foreground profile uses an isolated network namespace without host networking or port forwarding."
	}
	return fmt.Errorf("Compose service %q uses unsupported field %q. %s", service, field, hint)
}

func shellCommand(value any) (types.ShellCommand, error) {
	if value == nil {
		return nil, nil
	}
	var parsed types.ShellCommand
	err := parsed.DecodeMapstructure(value)
	if err == nil && parsed == nil {
		parsed = types.ShellCommand{}
	}
	return parsed, err
}
