# Enterprise Bot DevOps assignment

This repository contains a small Python HTTP service, its Helm chart, a setup script for kind, and the debugging lab. The service has two endpoints: `/` returns its name, version, and pod name; `/healthz` returns its health status.

## Run the service

You need Docker, kind, kubectl, and Helm. From the repository root, run:

```bash
./setup.sh
```

The script creates or reuses a kind cluster called `demo`, installs ingress-nginx, builds and loads the service image, and installs the chart in the `demo` namespace. It is intended to be run again after changes. On my first run, the ingress admission webhook was not ready when Helm called it; rerunning the script succeeded.

Check the Deployment and Service:

```bash
kubectl -n demo get deployment,service,ingress
kubectl -n demo get pods
```

To call the service directly, run this in one terminal:

```bash
kubectl -n demo port-forward service/enterprise-bot 8080:8080
```

Then, in another terminal:

```bash
curl http://127.0.0.1:8080/
curl http://127.0.0.1:8080/healthz
```

To test the Ingress rule, forward the nginx controller in one terminal:

```bash
kubectl -n ingress-nginx port-forward service/ingress-nginx-controller 8081:80
```

Then send a request with the host used by the chart:

```bash
curl -H 'Host: demo.local' http://127.0.0.1:8081/
```

I tested this route on the kind cluster and received the service JSON response. The chart values can be changed with Helm, including the replica count, image, app name, version, Ingress host, and resources. `APP_NAME` and `VERSION` come from a ConfigMap. Because the service reads them as environment variables, a ConfigMap change needs a pod restart before the response changes.

## Debugging lab

The lab uses the same cluster. The terminal investigation is in `lab/part4-session.log`, and the reasons for each chart change are in `lab/FINDINGS.md`.

```bash
cd lab
./scenario.sh up
./scenario.sh verify
```

On my last check, 9 of 11 verification checks passed. The reporter still failed readiness and `/report` after its RBAC permission was fixed. The API returned a valid pod list, but the supplied image reported `unexpected end of JSON input`. I left the supplied image and all workloads in place and documented what I checked in `FINDINGS.md`.

## Resource choices

The service requests `100m` CPU and `128Mi` memory per pod, with limits of `500m` CPU and `256Mi` memory. This is a small Flask service with two replicas, so I started with modest requests that fit on a local kind node. The higher limits leave room for short bursts. These are starting values, not numbers from a load test; I would measure real usage before using them in production.

## What I skipped

I did not add TLS to the demo Ingress, autoscaling, or the optional CI pipeline. The demo therefore serves plain HTTP, has a fixed replica count, and has no automated image scan or chart check. I also did not add automatic restarts when the ConfigMap changes, so changing its values alone does not update running pods. The reporter issue described above remains unresolved.

## What I would change for production

I would replace the community ingress-nginx controller because it has reached end of life. Depending on where the service runs, I would choose a Gateway API controller, AWS Load Balancer Controller on AWS, or a supported NGINX Ingress Controller like the one my current team uses. I would test the routes and TLS before moving traffic.

For scaling, I would use HPA if CPU usage follows traffic, or KEDA if another metric gives a better signal. I would first measure the service under load so I can set sensible resource limits and scaling targets. I would also add monitoring, alerts, image scanning in CI, and a controlled rollout when configuration changes.

## How I used AI

I used ChatGPT/Codex as a helper during this assignment. It helped me document the changes I made more quickly and understand Kubernetes errors while debugging. I am still learning Helm, so I also used it to understand the chart templates and how the values connect to them.

I did not take every suggestion as the answer. I checked the chart output, pod logs, and `./scenario.sh verify` after making changes. When the output showed a different problem, I went back to the logs and changed the explanation. The final findings describe what I observed in the cluster.
