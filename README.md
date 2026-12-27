# ARK

<p align="center">
  <img src="logo/ark-256.png" alt="Ark logo" width="160">
</p>

ARK is a Linux container engine in development.

The development CLI runs on the RuneScript VM. With `runescript` on your `PATH`, run:

```sh
./ark --help
./ark --version
./ark config check config/example.json
```

`config check` reads the supplied JSON file and prints the effective settings. A minimal file contains `{}`. The current settings are:

| Setting | Default | Accepted value |
| --- | --- | --- |
| `dataRoot` | `/var/lib/ark` | Absolute Linux path |
| `runtimeExecutable` | `crun` | Command name or absolute executable path |

The check validates the file's structure and values without creating a data directory or probing the runtime. It returns status 1 for a file or validation error and status 2 for invalid CLI usage.

Host libc qualification is deferred pending RuneScript support for external libc.

ARK is licensed under the [Apache License, Version 2.0](LICENSE).
