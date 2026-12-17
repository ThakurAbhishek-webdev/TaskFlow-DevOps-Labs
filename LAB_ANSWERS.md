# AI316B — TaskFlow DevOps practical: written answers

## Lab 1 — Docker Compose and Nginx
**1. Why use a user-defined bridge rather than the default bridge?**  
A user-defined bridge provides automatic DNS resolution by service name, isolates the application's containers from unrelated networks, and permits explicit control over membership. The frontend resolves `backend:3000`, while the backend resolves `postgres:5432` and `redis:6379`. No fixed container IPs are necessary. Unlike publishing ports, attaching containers to the bridge makes them reachable only to peers on the network (and the Docker host).

**2. How does Nginx work here? Why forward client headers?**  
Nginx listens on port 80, serves the built React files and forwards requests for `/api` and `/health` to Express on the internal network. A client connects to the proxy, not the backend. Host preserves the original requested host; X-Real-IP and X-Forwarded-For convey the client address and proxy chain; X-Forwarded-Proto conveys the original protocol. They support logging, routing and correct URL generation. Applications must only trust forwarded headers from trusted proxies; clients can forge them otherwise.

## Lab 2 — Image publishing and VM deployment
**1. Explain the image-to-VM lifecycle.**  
Build the frontend/backend images from Dockerfiles, assign explicit version tags such as `localhost:5000/ssed-frontend:1.0.0`, start and push to the registry, and check its manifest. Launch an Ubuntu VM, install Docker, configure private-network registry access and permit SSH and HTTP only. Pull images using the host IP (localhost inside the VM is the VM), transfer the environment and database initialization script securely, then start Compose detached with PostgreSQL and Redis. Confirm `docker ps`, HTTP health and blocked internal ports from the host. A new release is deployed by pulling its versioned image and recreating the affected service.

## Lab 3 — Terraform
**1. How does Terraform provision infrastructure declaratively? What do providers and state do?**  
HCL describes the target network, images, volumes, containers and web endpoint. Terraform constructs a dependency graph and computes changes rather than requiring a sequence of imperative commands. Providers communicate with the target infrastructure API, here Docker. State maps each Terraform address to a real managed object and retains resource metadata; it enables dependency tracking and drift detection. Because it can contain sensitive values, state must be protected and excluded from Git.

**2. What happens during init, plan, apply and destroy?**
- **init:** Initializes the working directory, installs provider plugins and configures the backend for state.
- **plan:** Reads known resources and compares desired and actual state; presents proposed changes without applying them. Exit code 0 with `-detailed-exitcode` indicates no changes; 2 indicates changes; 1 indicates an error.
- **apply:** Executes the reviewed changes following dependencies and updates state.
- **destroy:** Plans and removes managed infrastructure in dependency-safe order; it updates state to reflect deletion.

## Lab 4 — Kubernetes
**1. Explain the manifest fields.**

| Field | Meaning |
|---|---|
| apiVersion | Kubernetes API group/version used to interpret a resource, e.g. apps/v1. |
| kind | Object type, such as Deployment or Service. |
| metadata | Identity and labels (name, namespace, annotations). |
| spec | Desired configuration that the controller reconciles. |
| replicas | Number of desired Pod copies for a Deployment. |
| selector | Label expression identifying Pods owned by a Deployment or targeted by a Service. |
| template | Pod blueprint including labels, container image, ports, env and probes. |
| Service type | Exposure mode: ClusterIP is internal, NodePort exposes a port on the node. |
| port | Port where clients connect to the Service. |
| targetPort | Port on matching Pods to which Service traffic is forwarded. |

The three frontend replicas are reconciled automatically. Removing one causes the ReplicaSet to create a new Pod, while the Service selects ready endpoints.

## Lab 5 — Helm
**1. Explain install, upgrade, rollback and uninstall, including revision numbering.**  
Helm renders Kubernetes manifests from chart templates and values. Install creates the release at revision 1. Upgrade renders new values/chart content and records revision 2 on success. Rollback re-applies the stored configuration of an earlier revision but records a new monotonic revision (e.g. revision 3 when reverting to revision 1). Uninstall removes release-managed objects; history is removed unless explicitly retained. The demonstration compares image version 1.0.0 with a simulated UI regression in 2.0.0 and rolls back to 1.0.0.

## Lab 6 — Observability
**1. Differentiate Prometheus and Grafana.**  
Prometheus periodically scrapes metric endpoints, records time series, evaluates PromQL queries and alert expressions. Grafana queries Prometheus as a datasource and displays dashboards for operators. The former collects, stores and evaluates telemetry; the latter primarily visualizes it. Alertmanager can route Prometheus alert notifications, but is outside this lab's requirements.

**2. How do metrics, alerts and dashboards work together?**  
Request counters measure traffic, status codes expose error rates, histograms measure latency, and exporter metrics track CPU and memory. Alert expressions evaluate thresholds (e.g. p95 response latency greater than 500 ms or target availability equal to zero) for a sustained duration to reduce transient noise. Alert state identifies the incident, and dashboards reveal whether the failure correlates with reduced throughput, latency, CPU/memory pressure or downtime. Compare the incident time window with healthy baseline data, investigate the cause, restore the service and verify normal metrics. Notifications require a configured alert routing integration; pending/firing alert states are visible directly in Prometheus.
