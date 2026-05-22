# Notes

These notes outline the operational design choices, stability workarounds, and lifecycle decisions implemented during the Kubernetes and Docker configuration phase. This document serves as an engineering log for managing the `node-hostname` application profile on the cluster.

---

## Infrastructure Architecture Decisions

### 1. Cluster Stability via Startup Buffer Shields
* **The Context:** Initial baseline tests showed the application container requires a brief initialization window to successfully bind to port 3000. Under standard configurations, aggressive liveness checks can trigger premature container failure.
* **The Solution:** Implemented a native `startupProbe` with a 30-second buffer window (`failureThreshold: 6`, `periodSeconds: 5`). This explicitly tells the Kubernetes API to suspend all liveness and readiness evaluations until the runtime process signals it has completed its boot sequence. This completely eliminates early boot crash-loops without sacrificing long-term self-healing.

### 2. High Availability
* **The Context:** To meet production availability standards, the application layer is configured with 3 continuous replicas. 
* **The Solution:** Added a pod-level `podAntiAffinity` rule (`preferredDuringSchedulingIgnoredDuringExecution`) matching the `app: node-hostname` label across the `kubernetes.io/hostname` topology key. This instructs the scheduler to actively distribute the replicas across distinct physical or virtual worker nodes, preventing a localized node failure from knocking out the entire service.

### 3. Resource Allocation & Right-Sizing
* **The Context:** Running resource metrics via `metrics-server` (`kubectl top pods`) showed the minimal application layer idles around `1m` CPU and fluctuates between `34Mi` and `63Mi` of memory.
* **The Solution:** Tightened manifest allocations to an ultra-lean configuration to maximize cluster node density:
  * **Memory:** Set a `64Mi` request to match active deployment profiles, with a `128Mi` limit to guarantee safety buffers for the underlying engine runtime garbage collection.
  * **CPU:** Allocated a `5m` request and a `50m` limit. This leaves plenty of headroom for short HTTP spikes while ensuring that the entire 3-pod topology blocks less than 2% of a single node core.

---

## Improvements

### 4. Decoupling Core Probing Interfaces from Application Logic
* **The Context:** The application currently lacks dedicated health endpoints, which forced the infrastructure configuration to point all cluster lifecycle probes directly at the root user route (`/`). This creates an operational coupling between user-facing webpage rendering performance and process survival.
* **The Risk:** If the landing page undergoes an asset rendering slowdown, a heavy database query delay, or a localized template parsing bottleneck, Kubernetes will misinterpret this as a dead container process. The cluster engine will then initiate aggressive, cascading container restarts across otherwise perfectly healthy runtime pods—turning a minor performance dip into a total service outage.
* **The Infrastructure Fix:** Collaborate with the development team to introduce two low-overhead, independent diagnostic routes decoupled from the main webpage routes:
  * `/healthz` (Liveness): A bare-bones endpoint that immediately returns a `200 OK` as soon as the process binds to the port to verify runtime survival.
  * `/readyz` (Readiness): A fast path that verifies downstream networking or internal memory loop status before allowing the cluster load balancer to send real consumer ingress traffic to that specific replica slot.
  