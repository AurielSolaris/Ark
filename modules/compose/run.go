package main

import (
	"context"
	"fmt"
	"maps"
	"runtime"
	"slices"
	"strings"

	"github.com/compose-spec/compose-go/v2/cli"
	"github.com/compose-spec/compose-go/v2/types"
)

type runService struct {
	image      string
	command    types.ShellCommand
	entrypoint types.ShellCommand
}

func readRunService(ctx context.Context, filename, name string) (runService, error) {
	options, err := projectOptions(filename)
	if err != nil {
		return runService{}, err
	}
	if err := cli.WithNormalization(false)(options); err != nil {
		return runService{}, err
	}
	model, err := options.LoadModel(ctx)
	if err != nil {
		return runService{}, err
	}
	services, _ := model["services"].(map[string]any)
	if name == "" {
		if len(services) != 1 {
			return runService{}, fmt.Errorf("specify a service when the project does not contain exactly one service")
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
		case "image", "command", "entrypoint", "platform":
		default:
			if !strings.HasPrefix(key, "x-") {
				return runService{}, fmt.Errorf("Compose run does not support service field %q", key)
			}
		}
	}
	image, _ := fields["image"].(string)
	if image == "" {
		return runService{}, fmt.Errorf("Compose service %q needs an image reference", name)
	}
	if platform, _ := fields["platform"].(string); platform != "" && platform != "linux/"+runtime.GOARCH {
		return runService{}, fmt.Errorf("platform %q does not match linux/%s", platform, runtime.GOARCH)
	}
	command, err := shellCommand(fields["command"])
	if err != nil {
		return runService{}, err
	}
	entrypoint, err := shellCommand(fields["entrypoint"])
	if err != nil {
		return runService{}, err
	}
	return runService{image: image, command: command, entrypoint: entrypoint}, nil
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
