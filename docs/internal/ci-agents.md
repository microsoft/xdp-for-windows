# CI Agent Pools

General documentation for how to use 1ES hosted pools: [1es-hosted-pool-for-testing.md](https://mscodehub.visualstudio.com/undocking/_git/undocking?path=/docs/1es-hosted-pool-for-testing.md&_a=preview).

## 1ES Hosted Pools used by XDP

We own several 1ES Hosted Pools in the [`CoreOS_LIOF_WindowsXDP_dev`](https://ms.portal.azure.com/#@microsoft.onmicrosoft.com/resource/subscriptions/db4b9e5a-88c6-424a-8c94-728d1ce2ec67) subscription. These pools automatically provision VMs as needed for CI tests using managed images. We also have 1ES GitHub Actions pools; the GitHub pools share the same 1ES images as the Azure Pipelines pools.

| Pool Name                  | Configuration   | Resource Group                                                                                                                                                                        |
|----------------------------|-----------------|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| XDP-CI-1ES-Functional-2    | functional.json | [xdp-ci-functional-rg-2](https://ms.portal.azure.com/#@microsoft.onmicrosoft.com/resource/subscriptions/db4b9e5a-88c6-424a-8c94-728d1ce2ec67/resourceGroups/xdp-ci-functional-rg-2)   |
| XDP-CI-1ES-Spinxsk-2       | spinxsk.json    | [xdp-ci-spinxsk-rg-2](https://ms.portal.azure.com/#@microsoft.onmicrosoft.com/resource/subscriptions/db4b9e5a-88c6-424a-8c94-728d1ce2ec67/resourceGroups/xdp-ci-spinxsk-rg-2)         |
| xdp-ci-functional-gh       | functional.json | [xdp-ci-functional-gh-rg](https://ms.portal.azure.com/#@microsoft.onmicrosoft.com/resource/subscriptions/db4b9e5a-88c6-424a-8c94-728d1ce2ec67/resourceGroups/xdp-ci-functional-gh-rg) |
| xdp-ci-functional-arm64-gh | functional.json | [xdp-ci-functional-gh-rg](https://ms.portal.azure.com/#@microsoft.onmicrosoft.com/resource/subscriptions/db4b9e5a-88c6-424a-8c94-728d1ce2ec67/resourceGroups/xdp-ci-functional-gh-rg) |
| xdp-ci-spinxsk-gh          | spinxsk.json    | [xdp-ci-spinxsk-gh-rg](https://ms.portal.azure.com/#@microsoft.onmicrosoft.com/resource/subscriptions/db4b9e5a-88c6-424a-8c94-728d1ce2ec67/resourceGroups/xdp-ci-spinxsk-gh-rg)       |
| xdp-ci-spinxsk-arm64-gh    | spinxsk.json    | [xdp-ci-spinxsk-gh-rg](https://ms.portal.azure.com/#@microsoft.onmicrosoft.com/resource/subscriptions/db4b9e5a-88c6-424a-8c94-728d1ce2ec67/resourceGroups/xdp-ci-spinxsk-gh-rg)       |
| xdp-ci-fuzz-gh             | none            | [xdp-ci-fuzz-gh-rg](https://ms.portal.azure.com/#@microsoft.onmicrosoft.com/resource/subscriptions/db4b9e5a-88c6-424a-8c94-728d1ce2ec67/resourceGroups/xdp-ci-fuzz-gh-rg)             |
| xdp-ci-perf-gh             | none            | [xdp-ci-perf-gh-rg](https://ms.portal.azure.com/#@microsoft.onmicrosoft.com/resource/subscriptions/db4b9e5a-88c6-424a-8c94-728d1ce2ec67/resourceGroups/xdp-ci-perf-gh-rg)             |
| xdp-ci-perf-arm64-gh       | none            | [xdp-ci-perf-gh-rg](https://ms.portal.azure.com/#@microsoft.onmicrosoft.com/resource/subscriptions/db4b9e5a-88c6-424a-8c94-728d1ce2ec67/resourceGroups/xdp-ci-perf-gh-rg)             |

## 1ES Images

We use a mix of standardized and customized images across our agent pools.

Some images are shared across Azure Pipelines and GitHub pools; for example, `WS2022-Functional` is used by both `XDP-CI-1ES-Functional-2` in Azure Pipelines and `xdp-ci-functional-gh` in GitHub.

Some images are shared across pool types; for example, the `none` configuration is used by both `xdp-ci-fuzz-gh` and `xdp-ci-perf-gh`.

| Image Name                    | Configuration        | RESOURCE GROUP         |
|-------------------------------|----------------------|------------------------|
| WS2019-Functional             | functional.json      | xdp-ci-functional-rg-2 |
| WS2022-Functional             | functional.json      | xdp-ci-functional-rg-2 |
| WS2025-Functional             | functional.json      | xdp-ci-functional-rg-2 |
| WS2025-arm64-Functional       | functional.json      | xdp-ci-functional-rg-2 |
| WSPrerelease-Functional       | functional.json      | xdp-ci-functional-rg-2 |
| WSPrerelease-arm64-Functional | functional.json      | xdp-ci-functional-rg-2 |
| WS2019-Spinxsk                | spinxsk.json         | xdp-ci-spinxsk-rg-2    |
| WS2022-Spinxsk                | spinxsk.json         | xdp-ci-spinxsk-rg-2    |
| WS2025-Spinxsk                | spinxsk.json         | xdp-ci-spinxsk-rg-2    |
| WS2025-arm64-Spinxsk          | spinxsk.json         | xdp-ci-spinxsk-rg-2    |
| WSPrerelease-Spinxsk          | spinxsk.json         | xdp-ci-spinxsk-rg-2    |
| WSPrerelease-arm64-Spinxsk    | spinxsk.json         | xdp-ci-spinxsk-rg-2    |
| WS2019                        | none                 | xdp-ci-perf-gh-rg      |
| WS2022                        | none                 | xdp-ci-perf-gh-rg      |
| WS2025                        | none                 | xdp-ci-perf-gh-rg      |
| WS2025-arm64                  | none                 | xdp-ci-perf-gh-rg      |
| WSPrerelease                  | default.json         | xdp-ci-perf-gh-rg      |
| WSPrerelease-arm64            | default.json         | xdp-ci-perf-gh-rg      |

## Updating Image Configurations

Some of our 1ES managed images have extra configuration applied during image creation. These configurations are stored in JSON files at [.azure/agents](/.azure/agents). Whenever a configuration is updated, the author should:

1. Create a standalone PR consisting only of the JSON changes and corresponding [prepare-machine.ps1](/tools/prepare-machine.ps1).
2. Once the PR is approved, the author should navigate to the [Azure portal](https://ms.portal.azure.com/) and update each 1ES image with the new JSON. It may take several hours for the 1ES images to be rebuilt with the new configuration.
3. The author should then re-run GitHub actions on the pipelines and validate the new configuration has taken effect.
4. The author completes the PR.

## Investigating disconnected CI agents

A lost-agent or runner-disconnected result is not proof of a system bugcheck.
The same symptom can follow a reboot, process crash, resource exhaustion, or
host/network failure. When the agent disappears before uploading logs, arrange
to preserve a reproduction VM instead of repeatedly rerunning without evidence.

### Triage the available evidence

- Record the run and attempt, source revision, failing job configuration, image
  version, and failure time. Check the last completed step and any annotations.
- Inspect uploaded logs and dumps first. A watchdog live dump is not itself a
  bugcheck dump, and a successful image rebuild does not prove that the guest
  OS build is current.
- Compare the affected OS/architecture combinations and recent image or setup
  changes. Do not assume that superficially similar disconnects have one cause.

### Arrange a temporary debug hold

The current operational instructions are maintained by 1ES:

- [Hold a machine for debugging](https://eng.ms/docs/coreai/devdiv/one-engineering-system-1es/1es-docs/1es-hosted-azure-devops-pools/hold-machine-for-debugging.html).
- [Restart FAQ and restart-specific capture guidance](https://eng.ms/docs/coreai/devdiv/one-engineering-system-1es/1es-docs/1es-hosted-azure-devops-pools/debugging-restarts.html#debugging-a-restart).

These pages require Microsoft-internal access. Use them for current eligibility,
controls, access methods, and lease management rather than copying provider API
payloads into this repository.

1. Coordinate with the pool owner. Configure a small, time-bounded debug profile
   for the affected workload, accounting for capacity, cost, and any impact on
   other jobs. Prefer an isolated diagnostic pool when practical.
2. Select the hold policy appropriate to the failure. A hold triggered only by a
   pipeline-reported failure can miss restart cases classified as cancellations;
   follow the restart-specific guidance for these otherwise blind failures.
3. Verify that configuration has completed successfully before rerunning the
   matching job or matrix leg. An accepted update is not proof that the settings
   are active.
4. When a VM is held, pause additional reproduction attempts and note its lease
   expiry. Access it through the documented, authorized lease workflow.

### Inspect the guest and clean up

Preserve the relevant crash dump, System/Application event logs, and agent logs
before releasing the VM or allowing its lease to expire. Look for actual bugcheck
records, restart history, process/service failures, and memory or disk pressure.
An unexpected-shutdown event alone does not establish a bugcheck. Confirm the
guest OS build and component versions as well as the configured image name.

Keep credentials, shareable access links, raw memory dumps, and unredacted logs
in approved restricted storage, not public issues or PRs. Publish only sanitized
findings and the minimum reproduction context; omit infrastructure identifiers
and access details that are not needed to explain the code or test failure.

After evidence collection, release held leases and restore the pool's previous
configuration, including temporary debug/hold settings. Verify the resulting
pool state and remaining leases even if no failure reproduced. Lease expiry is
not a substitute for removing temporary pool-level configuration.

Resume validation on clean test machines after addressing the diagnosed cause.
Do not hide an unclassified disconnect by weakening stress coverage or treating
missing diagnostic artifacts as a successful test.
