```markdown
# Findings — Part 4 debug lab

## Defect 1

**Symptom**

```text
Error: 1 error occurred:
    * Job.batch "migrate" is invalid:
      spec.template.spec.restartPolicy: Required value:
      valid values: "OnFailure", "Never"
```

**Cause**

The migration Job used `restartPolicy: Always`, which is invalid for Kubernetes Jobs.

**Fix**

Changed the migration Job to:

```yaml
restartPolicy: OnFailure
```

`OnFailure` allows the Job to retry failed containers and is valid for a Kubernetes Job.

**How I found it**

Ran:

```bash
./scenario.sh up
```

Helm rejected the Job before the rest of the chart could install.

---

## Defect 2

**Symptom**

```text
Error: container has runAsNonRoot and image has non-numeric user (nonroot),
cannot verify user is non-root
```

**Cause**

The supplied image declares its user by the name `nonroot`. Kubernetes could not verify that named user when `runAsNonRoot: true` was set.

**Fix**

Removed `runAsNonRoot: true` from the lab workload templates. The image's own user configuration remains in control.

**How I found it**

Ran:

```bash
kubectl describe pod -n debug-lab backend-<pod-name>
```

The failure appeared in the pod Events section.

---

## Defect 3

**Symptom**

```text
eb-debug-app 2.0.0 starting: mode=api
listening on :8081 (image default is 8081; set PORT to override)
```

The readiness probe queried port `8080` and failed.

**Cause**

The chart configured the Kubernetes container port and probes as `8080`, but did not set the application's `PORT` environment variable. The image therefore listened on its default port `8081`.

**Fix**

Added:

```yaml
PORT: "8080"
```

to the workload environment values so the application listens on the same port used by the Service and probes.

**How I found it**

Ran:

```bash
kubectl logs -n debug-lab <backend-pod>
```

The startup message showed the actual listening port.

---

## Environment issue — ARM64 host and supplied image

**Symptom**

The initial lab run was performed on an ARM64 host:

```text
Linux ... aarch64 aarch64 aarch64 GNU/Linux
```

The backend container failed with:

```text
exec /eb-debug-app: exec format error
```

After AMD64 emulation was enabled, the process started but crashed:

```text
SIGSEGV: segmentation violation
```

**Cause**

The supplied prebuilt lab image is compiled for AMD64, while the initial kind node was ARM64. The image could not run reliably through emulation.

**Action**

I preserved the ARM64 investigation in the session recording and moved the lab to an x86_64 machine so the supplied image could run natively. The image repository and tag were unchanged.

**How I found it**

Checked the host and Kubernetes node architectures:

```bash
uname -a
kubectl get nodes -o wide
```

Both reported ARM64. Container logs showed the architecture-related execution failure.

---

## Defect 4

**Symptom**

Pending until the x86_64 lab run is completed.

**Cause**

Pending investigation.

**Fix**

Pending investigation.

**How I found it**

Pending investigation.

---

## Defect 5

**Symptom**

Pending until the x86_64 lab run is completed.

**Cause**

Pending investigation.

**Fix**

Pending investigation.

**How I found it**

Pending investigation.

---

## Defect 6

**Symptom**

Pending until the x86_64 lab run is completed.

**Cause**

Pending investigation.

**Fix**

Pending investigation.

**How I found it**

Pending investigation.

---

If you run out of time on any defect, describe the next diagnostic step and the evidence you would collect.

