# Findings — Part 4 debug lab

The terminal investigation is recorded in `part4-session.log`. The chart changes below retain all workloads and the supplied image `docker.io/ebinterview/eb-debug-app:1.0.1`. I observed seven distinct chart problems while working through the lab; several symptoms were masked until earlier problems were fixed.

## 1. Migration Job rejected by the API

**Symptom** — `./scenario.sh up` printed:

```text
Job.batch "migrate" is invalid: spec.template.spec.restartPolicy: Required value: valid values: "OnFailure", "Never"
```

**Cause** — A Job cannot use `restartPolicy: Always`.

**Fix** — Set `restartPolicy: OnFailure` in `templates/migrate-job.yaml`.

**How I found it** — Helm's first installation error named the invalid field. After correcting it, the Job completed.

## 2. Named image user rejected by `runAsNonRoot`

**Symptom** — `kubectl describe pod -n debug-lab ...` showed:

```text
Error: container has runAsNonRoot and image has non-numeric user (nonroot), cannot verify user is non-root
```

**Cause** — The image specifies the user by name; kubelet cannot verify its numeric UID for `runAsNonRoot: true`.

**Fix** — Removed `runAsNonRoot: true` from the affected chart template. The image's own non-root user remains in effect.

**How I found it** — Checked pod Events after the chart installed but the container would not start.

## 3. Application port differed from probes and Services

**Symptom** — `kubectl logs -n debug-lab <backend-pod>` showed:

```text
listening on :8081 (image default is 8081; set PORT to override)
```

The chart's probes and Service targeted 8080.

**Cause** — A Kubernetes `containerPort` declaration does not change the port on which the process listens.

**Fix** — Set `PORT: "8080"` in each HTTP workload's environment values. Backend, gateway, worker, reporter, and metrics now use the same application and probe port.

**How I found it** — Compared the startup log with the rendered probe and Service ports.

## 4. Gateway called the wrong namespace

**Symptom** — `kubectl -n debug-lab logs gateway-cd875d664-g9ndh` showed:

```text
readiness failed: backend not reachable: GET http://backend.default.svc:8080/healthz: Get "http://backend.default.svc:8080/healthz": dial tcp: lookup backend.default.svc on 10.96.0.10:53: no such host
```

**Cause** — `BACKEND_URL` used `default`, while the backend Service lives in `debug-lab`.

**Fix** — Set `BACKEND_URL: "http://backend.debug-lab.svc:8080"` in `values.yaml`.

**How I found it** — The gateway log identified the failing DNS name. The verifier later reported `gateway /status reports backend=ok`.

## 5. Reporter RoleBinding targeted the wrong ServiceAccount

**Symptom** — Reporter logs showed:

```text
pods is forbidden: User "system:serviceaccount:debug-lab:reporter" cannot list resource "pods" in API group "" in the namespace "debug-lab"
```

**Cause** — The reporter Deployment uses the `reporter` ServiceAccount, but the RoleBinding subject was `default`.

**Fix** — Changed the RoleBinding subject to `reporter` in `templates/rbac.yaml`.

**How I found it** — Compared `serviceAccountName` in the reporter Deployment with the RoleBinding subject and checked `kubectl auth can-i list pods -n debug-lab --as=system:serviceaccount:debug-lab:reporter`; the verifier now passes that permission check.

## 6. Worker cache path was read-only

**Symptom** — `kubectl -n debug-lab logs worker-5bdfb5c9f8-xvqbf` showed:

```text
FATAL: worker could not initialise its cache: mkdir /var/cache/app: read-only file system — the process needs a writable directory at /var/cache/app (mount a volume there, or set CACHE_DIR)
```

**Cause** — The container has `readOnlyRootFilesystem: true`, but the worker writes a cache at `/var/cache/app`.

**Fix** — Mounted an `emptyDir` volume at `/var/cache/app` in `templates/worker.yaml` while retaining the read-only root filesystem.

**How I found it** — Read the previous container log after `CrashLoopBackOff`; the verifier now reports `worker: 1/1 ready` and no crash-looping pods.

## 7. Metrics CPU request could not be scheduled

**Symptom** — `kubectl -n debug-lab describe pod metrics-7687898774-h95ws` showed:

```text
Warning  FailedScheduling  0/1 nodes are available: 1 Insufficient cpu.
```

The pod requested 2 CPUs and limited itself to 4 CPUs. The environment LimitRange caps a container at 1 CPU.

**Cause** — The metrics request exceeded available node CPU, so the pod stayed Pending.

**Fix** — Set the metrics CPU request to `50m` and limit to `200m` in `values.yaml`.

**How I found it** — Inspected the Pending pod's Events and compared its resources with the immutable `cluster-state/limits.yaml`. The verifier now reports `metrics: 1/1 ready`.

## Remaining reporter failure in the supplied image

After the RBAC fix, the reporter reaches the API but still fails readiness:

```text
pod list failed: parse pod list: unexpected end of JSON input
GET /healthz -> 503
```

`kubectl --as=system:serviceaccount:debug-lab:reporter -n debug-lab get pods -o json | python3 -m json.tool` parsed successfully. An in-cluster probe using that ServiceAccount received HTTP 200 and a 129,955-byte pod-list response. I also tested the unchanged image against a temporary HTTPS API serving valid PodList JSON: a small response returned `/healthz` 200, while a larger response returned `/healthz` 503 with the same parse error. This points to response truncation or incomplete reading inside the supplied image; its source is unavailable, so I cannot identify the exact code path. I did not change the image or remove workloads to hide the error.

The verifier's temporary `eb-verify-probe` pod also remained Completed after one run. While that pod name was occupied, the script suppressed its error and reported backend and gateway probe failures even though both Deployments were Ready. Removing only that completed temporary probe and rerunning the unmodified verifier yielded:

```text
PASS  migrate Job completed
PASS  deployment backend: 1/1 ready
PASS  deployment gateway: 1/1 ready
PASS  deployment worker: 1/1 ready
FAIL  deployment reporter: 0/1 ready
PASS  deployment metrics: 1/1 ready
PASS  no pods in CrashLoopBackOff
PASS  ServiceAccount debug-lab/reporter can list pods
PASS  backend answers on http://backend:8080/healthz
PASS  gateway /status reports backend=ok
FAIL  reporter /report does not return a pod count
2 check(s) failing, 9 passing.
```

## Environment note — ARM64 host

The initial investigation ran on ARM64; `uname -a` reported `aarch64`. The AMD64-only prebuilt lab image first failed with `exec /eb-debug-app: exec format error`; emulation later produced a segmentation fault. I moved to an x86_64 host and retained that initial investigation in the session recording. The image repository and tag were unchanged.
