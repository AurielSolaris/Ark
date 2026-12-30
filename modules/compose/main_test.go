package main

import (
	"context"
	"os"
	"path/filepath"
	"reflect"
	"strings"
	"testing"

	v1 "github.com/google/go-containerregistry/pkg/v1"
)

func TestInspectNodeToolchain(t *testing.T) {
	t.Setenv("COMPOSE_DISABLE_ENV_FILE", "false")
	t.Setenv("ARK_TEST_NODE_TAG", "24-alpine")
	dir := t.TempDir()
	write(t, dir, ".env", "ARK_TEST_NODE_TAG=22-alpine\nARK_TEST_NODE_BUILD=./frontend\n")
	filename := write(t, dir, "compose.yaml", `name: node-toolchain
x-node: &node
  image: node:${ARK_TEST_NODE_TAG}
  command: ["node", "--version"]
services:
  npm:
    <<: *node
    profiles: ["dev"]
  frontend:
    build: ${ARK_TEST_NODE_BUILD:?missing .env}
`)

	got, err := inspect(context.Background(), filename)
	if err != nil {
		t.Fatal(err)
	}
	want := summary{Name: "node-toolchain", Services: []service{
		{Name: "frontend", Build: true},
		{Name: "npm", Image: "node:24-alpine"},
	}}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("got %+v, want %+v", got, want)
	}
}

func TestInspectRejectsMalformedAndInvalidCompose(t *testing.T) {
	dir := t.TempDir()
	for name, contents := range map[string]string{
		"malformed.yaml": "services: [\n",
		"invalid.yaml":   "services:\n  node:\n    image: [node, alpine]\n",
	} {
		t.Run(name, func(t *testing.T) {
			if _, err := inspect(context.Background(), write(t, dir, name, contents)); err == nil {
				t.Fatal("accepted invalid Compose file")
			}
		})
	}
}

func TestRunSelectsSingleServiceAndPreservesArguments(t *testing.T) {
	dir := t.TempDir()
	name := write(t, dir, "compose.yaml", `name: node-toolchain
services:
  node:
    image: node:24-alpine
    entrypoint: []
    command: ["node", "-e", "console.log('hello world')"]
`)
	selected, err := readRunService(context.Background(), name, "")
	if err != nil {
		t.Fatal(err)
	}
	if selected.image != "node:24-alpine" {
		t.Fatalf("selected image %q", selected.image)
	}
	got, err := processFor(selected, v1.Config{
		Entrypoint: []string{"/entrypoint"},
		Cmd:        []string{"ignored"},
		Env:        []string{"PATH=/toolchain/bin"},
	})
	if err != nil {
		t.Fatal(err)
	}
	want := processConfig{Args: []string{"node", "-e", "console.log('hello world')"}, Env: []string{"PATH=/toolchain/bin"}, Cwd: "/"}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("got %+v, want %+v", got, want)
	}
}

func TestRunRejectsHostMounts(t *testing.T) {
	name := write(t, t.TempDir(), "compose.yaml", `name: node-toolchain
services:
  node:
    image: node:24-alpine
    volumes: [".:/host"]
`)
	if _, err := readRunService(context.Background(), name, "node"); err == nil || !strings.Contains(err.Error(), "volumes") {
		t.Fatalf("expected unsupported volumes, got %v", err)
	}
}

func write(t *testing.T, dir, name, contents string) string {
	t.Helper()
	path := filepath.Join(dir, name)
	if err := os.WriteFile(path, []byte(contents), 0o600); err != nil {
		t.Fatal(err)
	}
	return path
}

func TestComposeEnvironment(t *testing.T) {
	t.Setenv("COMPOSE_DISABLE_ENV_FILE", "false")
	t.Setenv("ARK_TEST_INHERIT", "host")
	dir := t.TempDir()
	write(t, dir, ".env", "ARK_TEST_DOTENV=dot\nARK_TEST_INHERIT=ignored\n")
	cases := map[string]string{
		"map": `environment:
      ARK_TEST_INHERIT:
      ARK_TEST_SPRINT_MISSING:
      REPLACED: from-service
      EMPTY: ""
      INTERPOLATED: "${ARK_TEST_DOTENV}"
      NUMBER: 123`,
		"list": `environment:
      - ARK_TEST_INHERIT
      - ARK_TEST_SPRINT_MISSING
      - REPLACED=from-service
      - EMPTY=
      - INTERPOLATED=${ARK_TEST_DOTENV}
      - NUMBER=123`,
	}
	for name, environment := range cases {
		t.Run(name, func(t *testing.T) {
			file := write(t, dir, name+".yaml", `name: env-fixture
services:
  probe:
    image: node:24-alpine
    `+environment+"\n")
			service, err := readRunService(context.Background(), file, "")
			if err != nil {
				t.Fatal(err)
			}
			process, err := processFor(service, v1.Config{
				Cmd: []string{"/probe"},
				Env: []string{"FROM_IMAGE=kept", "REPLACED=base", "ARK_TEST_SPRINT_MISSING=base"},
			})
			if err != nil {
				t.Fatal(err)
			}
			want := []string{"ARK_TEST_INHERIT=host", "EMPTY=", "FROM_IMAGE=kept", "INTERPOLATED=dot",
				"NUMBER=123", "PATH=/usr/local/bin:/usr/bin:/bin", "REPLACED=from-service"}
			if !reflect.DeepEqual(process.Env, want) {
				t.Fatalf("environment = %v, want %v", process.Env, want)
			}
		})
	}
}

func TestUnsupportedFieldReportsServiceAndAlternative(t *testing.T) {
	file := write(t, t.TempDir(), "compose.yaml", `services:
  node:
    image: node:24-alpine
    env_file: missing.env
`)
	_, err := readRunService(context.Background(), file, "")
	if err == nil || !strings.Contains(err.Error(), `"node" uses unsupported field "env_file"`) ||
		!strings.Contains(err.Error(), "Declare the variables in environment") {
		t.Fatalf("unexpected validation error: %v", err)
	}
}

func TestRejectsUnsupportedPullPolicy(t *testing.T) {
	file := write(t, t.TempDir(), "compose.yaml", `services:
  node:
    image: node:24-alpine
    pull_policy: daily
`)
	_, err := readRunService(context.Background(), file, "")
	if err == nil || !strings.Contains(err.Error(), `"node" pull_policy "daily" is unsupported`) {
		t.Fatalf("unexpected policy error: %v", err)
	}
}
