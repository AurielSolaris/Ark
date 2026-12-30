package main

import (
	"context"
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"

	"github.com/AurielSolaris/Ark/modules/compose/imagestore"
	"github.com/compose-spec/compose-go/v2/cli"
)

type service struct {
	Name  string `json:"name"`
	Image string `json:"image"`
	Build bool   `json:"build"`
}

type summary struct {
	Name     string    `json:"name"`
	Services []service `json:"services"`
}

func projectOptions(filename string) (*cli.ProjectOptions, error) {
	path, err := filepath.Abs(filename)
	if err != nil {
		return nil, err
	}
	info, err := os.Stat(path)
	if err != nil {
		return nil, err
	}
	if !info.Mode().IsRegular() {
		return nil, fmt.Errorf("%s must be a regular file", filename)
	}
	return cli.NewProjectOptions([]string{path},
		cli.WithWorkingDirectory(filepath.Dir(path)),
		cli.WithOsEnv,
		cli.WithEnvFiles(),
		cli.WithDotEnv,
		cli.WithProfiles([]string{"*"}),
		cli.WithoutEnvironmentResolution,
		cli.WithoutLabelsResolution,
	)
}

func inspect(ctx context.Context, filename string) (summary, error) {
	options, err := projectOptions(filename)
	if err != nil {
		return summary{}, err
	}
	project, err := options.LoadProject(ctx)
	if err != nil {
		return summary{}, err
	}
	result := summary{Name: project.Name, Services: make([]service, 0, len(project.Services))}
	for _, name := range project.ServiceNames() {
		config := project.Services[name]
		result.Services = append(result.Services, service{Name: name, Image: config.Image, Build: config.Build != nil})
	}
	return result, nil
}

func imageCommand(args []string) (any, error) {
	store, err := imagestore.Default()
	if err != nil {
		return nil, err
	}
	switch {
	case len(args) == 1 && args[0] == "list":
		return store.List()
	case len(args) == 2 && args[0] == "inspect":
		return store.Inspect(args[1])
	case len(args) == 2 && args[0] == "remove":
		return store.Remove(args[1])
	case len(args) == 1 && args[0] == "prune":
		return store.Prune()
	default:
		return nil, fmt.Errorf("usage: ark-compose images list | inspect REFERENCE | remove REFERENCE | prune")
	}
}

func main() {
	var result any
	var err error
	ctx := context.Background()
	switch {
	case len(os.Args) == 2:
		result, err = inspect(ctx, os.Args[1])
	case len(os.Args) >= 3 && os.Args[1] == "images":
		result, err = imageCommand(os.Args[2:])
	case len(os.Args) == 5 && os.Args[1] == "prepare":
		result, err = prepare(ctx, os.Args[2], os.Args[3], os.Args[4])
	case len(os.Args) >= 4 && os.Args[1] == "prepare-image":
		result, err = prepareImage(ctx, os.Args[2], os.Args[3], os.Args[4:])
	default:
		fmt.Fprintln(os.Stderr, "usage: ark-compose FILE | prepare FILE SERVICE DIRECTORY | prepare-image IMAGE DIRECTORY [COMMAND...] | images COMMAND")
		os.Exit(2)
	}
	if err == nil {
		err = json.NewEncoder(os.Stdout).Encode(result)
	}
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}
