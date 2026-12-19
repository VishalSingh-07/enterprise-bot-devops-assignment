# Answers

## Q1. Migrating from ingress-nginx to Gateway API

I’d start with `kubectl get ingress -A` and save the current Ingress YAML. For each of the 40 routes, I’d note the hostname, path, backend service, TLS secret, and nginx annotations. I’d also check which hosts use redirects, rewrites, or login rules, because those are more likely to behave differently.

Before choosing a controller or version, I’d read the Gateway API migration guide and the controller’s docs. I’d check that it supports the routes and nginx features we use. Then I’d install it alongside ingress-nginx, with its own address.

I’d start with one simple service. I’d create its HTTPRoute and test the new address using the real hostname, before changing DNS. I’d compare the response, status code, redirects, and certificate with the old route. I’d also check the application logs to make sure requests reach the right service.

I’d lower the DNS TTL ahead of the switch. Then I’d move one low-risk hostname and watch its errors and response times. I’d test it again from outside the cluster. If it broke, I’d point DNS back to the old address and check the failed route before trying again. Both controllers would stay running while DNS caches updated, so either address could still serve requests.

I’d move the other hostnames in small groups, testing the routes with nginx-specific settings carefully. I’d remove ingress-nginx only after every hostname works on Gateway and the old controller is no longer receiving traffic. I’d expect path matching, rewrites, login rules, and TLS to need the most care.
