# Container task manager

The current dashboard shows foreground container snapshots from `crun`. The resource views described below are planned. Foreground runs currently disable cgroup management and the dashboard reports that their metrics are unavailable.

The Ark window will provide a resource view for each running container. An operator can see CPU usage, current memory and its configured limit, block I/O rates, and the number of processes without opening logs or a shell.

The Linux metrics collector will read cgroup v2 counters for the cgroup tracked by the supervisor. CPU and block I/O rates come from successive counter samples. The supervisor will publish timestamped samples on the local control protocol. The desktop subscribes through a client module, so closing the window has no effect on the workload or its resource limits.

The view needs managed containers with tracked cgroups. Stopped containers and workloads with unavailable counters should show their state and the time of the last valid sample. The local runtime smoke profile uses disabled cgroup management.
