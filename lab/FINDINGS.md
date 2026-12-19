# Findings — Part 4 debug lab

## Defect 1

**Symptom**

`./scenario.sh up` failed before the chart finished installing:

```text
Job.batch "migrate" is invalid: spec.template.spec.restartPolicy: Required value: valid values: "OnFailure", "Never"
```

**Cause**

The migration Job had `restartPolicy: Always`. That value is not valid for a Job.

**Fix**

I changed the Job to use `restartPolicy: OnFailure`.

**How I found it**

This was the first Helm error. I fixed it and ran `./scenario.sh up` again so I could see what the pods were doing.

---

## Defect 2

**Symptom**

A pod would not start. In `kubectl describe pod`, I found:

```text
Error: container has runAsNonRoot and image has non-numeric user (nonroot), cannot verify user is non-root
```

**Cause**

The image declares its user as `nonroot` rather than a numeric UID. Kubelet could not check that user against `runAsNonRoot: true`.

**Fix**

I removed `runAsNonRoot: true` from the affected template. The container still uses the `nonroot` user set by the image.

**How I found it**

I looked at the pod Events because there were no useful application logs—the container had not started yet.

---

## Defect 3

**Symptom**

The logs showed the application listening on 8081:

```text
listening on :8081 (image default is 8081; set PORT to override)
```

The chart's Service and probes were using 8080.

**Cause**

Setting `containerPort` in a Deployment does not tell the application which port to listen on. Without a `PORT` variable, this image uses 8081.

**Fix**

I set `PORT: "8080"` in the environment values for the HTTP workloads.

**How I found it**

I checked the startup log against the Deployment and Service ports, then reapplied the chart and checked readiness again.

---

## Environment issue — ARM64 host and supplied image

**Symptom**

On my first machine, `uname -a` showed `aarch64`. The image failed with:

```text
exec /eb-debug-app: exec format error
```

I tried AMD64 emulation, but then saw:

```text
SIGSEGV: segmentation violation
```

**Cause**

The supplied image is built for AMD64 and did not run reliably on the ARM64 kind node.

**Action**

I moved to an x86_64 machine. I kept the earlier work in `part4-session.log` and did not change the image name or tag.

**How I found it**

I compared `uname -a` with `kubectl get nodes -o wide`, then checked the container logs.

---

## Defect 4

**Symptom**

The gateway was running but not Ready. Its log said:

```text
readiness failed: backend not reachable: GET http://backend.default.svc:8080/healthz: Get "http://backend.default.svc:8080/healthz": dial tcp: lookup backend.default.svc on 10.96.0.10:53: no such host
```

**Cause**

The gateway looked for `backend` in the `default` namespace. The Service is in `debug-lab`.

**Fix**

I changed `BACKEND_URL` to `http://backend.debug-lab.svc:8080`.

**How I found it**

The wrong namespace was visible in the gateway log. After the change, `./scenario.sh verify` reported `gateway /status reports backend=ok`.

---

## Defect 5

**Symptom**

The reporter logged a 403 when it tried to list pods:

```text
pods is forbidden: User "system:serviceaccount:debug-lab:reporter" cannot list resource "pods" in API group "" in the namespace "debug-lab"
```

**Cause**

The reporter pod uses the `reporter` ServiceAccount, but the RoleBinding was giving the permission to `default`.

**Fix**

I changed the RoleBinding subject to `reporter`.

**How I found it**

The 403 included the ServiceAccount name. I compared it with the reporter Deployment and the RoleBinding. After the change, `kubectl auth can-i list pods -n debug-lab --as=system:serviceaccount:debug-lab:reporter` returned `yes`.

---

## Defect 6

**Symptom**

The worker kept restarting. Its log showed:

```text
FATAL: worker could not initialise its cache: mkdir /var/cache/app: read-only file system — the process needs a writable directory at /var/cache/app (mount a volume there, or set CACHE_DIR)
```

**Cause**

The root filesystem was read-only, but the worker needed to write its cache under `/var/cache/app`.

**Fix**

I mounted an `emptyDir` at `/var/cache/app` and kept the read-only root filesystem setting.

**How I found it**

I read the worker's previous logs after seeing `CrashLoopBackOff`, then checked the pod's mounts. The next verifier run showed the worker at `1/1 ready`.

---

## Defect 7

**Symptom**

The metrics pod stayed Pending. Its Events showed:

```text
Warning  FailedScheduling  0/1 nodes are available: 1 Insufficient cpu.
```

The chart asked for 2 CPUs and set a 4 CPU limit.

**Cause**

The request was too high for the kind node, so the scheduler could not place the pod.

**Fix**

I changed the metrics request to `50m` and its limit to `200m`.

**How I found it**

I used `kubectl describe pod` on the Pending pod and checked its resource values. Metrics became `1/1 ready` after I reapplied the chart.

---

## Reporter still failing

**Symptom**

Fixing the RoleBinding removed the 403, but the reporter still returned 503:

```text
pod list failed: parse pod list: unexpected end of JSON input
GET /healthz -> 503
```

**Cause**

The permission error was fixed, but the reporter still failed while parsing the pod list. I checked the response with `kubectl get pods -o json` and it was valid JSON. I could not see why the application treats it as incomplete because the image source was not provided.

**Fix**

I did not find a safe chart change for this. I left the supplied image and all workloads in place.

**How I found it**

I checked the reporter logs, confirmed the ServiceAccount could list pods, and validated the JSON returned by the API. The last `./scenario.sh verify` passed 9 checks and failed the 2 reporter checks.

```text
 ./scenario.sh verify
==> verifying goal state in namespace debug-lab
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

2 check(s) failing, 9 passing. Keep digging — every failure is a symptom.
```
