# SpinXsk stress testing

SpinXsk repeatedly creates, configures, activates, exercises, and closes AF_XDP
sockets while other threads change interface state and inject traffic. It is
intended to expose lifetime, synchronization, error-handling, and resource
failures, not to measure throughput or reproduce a deterministic packet stream.

## Test model

Each queue has randomized socket scenarios, concurrent configuration fuzzers,
and packet-processing workers. Scenarios include different RX/TX combinations,
ring sizes, shared UMEM, and interface modes. Administrative operations such as
adapter restarts overlap this work unless `-CleanDatapath` is specified.

Two test drivers provide complementary coverage:

- `XDPMP` exercises sockets against the test miniport. `-TxInspect` adds
  independent Winsock traffic to exercise TX inspection.
- `FNMP` injects randomized received frames, including fragmented buffer layouts
  subject to the header-contiguity requirements of the receiving OS.

With eBPF enabled, a separate worker continuously loads, test-runs, and closes
programs concurrently with socket, interface, map, and traffic fuzzing. Keeping
this worker independent prevents program-loading latency from blocking socket
setup; it does not skip the test-run path.

## Prerequisites and remote setup

Always run driver tests on a separate test machine. Use the
[remote testing workflow](remote-testing.md) and pass `-ComputerName` explicitly
on every test command. Test signing, Driver Verifier, fault injection, and
other machine preparation can change system state; never apply them to the
development machine.

Build locally, then prepare the remote test machine:

```powershell
.\tools\build.ps1
.\tools\prepare-machine.ps1 -ComputerName <machine> -ForSpinxskTest
```

Match the OS-specific eBPF setup to the environment being tested. CI's source of
truth is the stress matrix in [ci.yml](../.github/workflows/ci.yml), including
private-stack preparation on systems with preinstalled eBPF. The
[stress image configuration](../.azure/agents/spinxsk.json) also records
Verifier settings and the legacy TDX/NetBT service configuration used by CI.

## Running

For a CI-style XDPMP run:

```powershell
.\tools\spinxsk.ps1 -ComputerName <machine> -Config Debug -Platform x64 `
    -Driver XDPMP -XdpmpPollProvider FNDIS -QueueCount 2 -Minutes 10 `
    -Stats -EnableEbpf -SuccessThresholdPercent 1
```

Use `-Driver FNMP` for received-frame injection. Add `-TxInspect` only for an
XDPMP run. Adapt configuration, architecture, and eBPF preparation to the
matching CI leg rather than dropping coverage to work around a failure.

Omit `-Minutes` (or use zero) to repeat until Ctrl+C or a failure:

```powershell
.\tools\spinxsk.ps1 -ComputerName <machine> -Driver FNMP -Stats
```

The PowerShell wrapper runs the executable in iterations of at most ten minutes,
installing and cleaning up components around each iteration. A finite duration
is a wrapper budget, not an exact wall-clock limit: setup and cleanup add time.
Test failures remain fatal even during an unbounded run.

CI allows twenty minutes of setup/cleanup headroom around the ten-minute PR and
sixty-minute main wrapper budgets. Fault-injected eBPF MSI retries can consume
over ten minutes before native stress starts. This outer action budget does not
change the requested stress duration, native watchdogs, or success thresholds.

The executable's help lists the low-level options. The wrapper exposes the
common configuration, duration, logging, driver, and watchdog options.
`-CleanDatapath` avoids disruptive actions and therefore changes the coverage;
do not use it as a substitute for the normal stress configuration.

## Setup deadlines and statistics

`-SetupTimeoutMs` defaults to 2000 ms in both the executable and wrapper and
accepts 500-5000 ms. CI uses that default. The native executable's default
success threshold is 50%; CI explicitly selects 1% under fault injection.

One scenario is measured at the 500 ms checkpoint and the configured deadline,
using a common monotonic start immediately before starting its fuzzers. The
first completion is timestamped before signaling the event. Remaining waits
are calculated from the absolute deadlines, so scheduling or tracing delays do
not grant extra setup time or count a late completion as on time.

`-Stats` reports setup-stage progress and packet counters. Paired deadline output
distinguishes early completions, rescues after 500 ms, final timeouts,
interruptions, and completions observed during teardown. Raw rates include
initialization failures; the success gate separately excludes interface-absent
bind failures that race adapter restarts. Deadline trace flags are independent
observations, not a coherent snapshot or an ordering guarantee.

eBPF statistics distinguish load attempts from calls to `bpf_prog_test_run_opts`.
A test call is not a successful execution assertion: its inputs are fuzzed and
errors are expected. Under fault injection, a leg may attempt loads without
reaching a test call. Keep that distinction when interpreting coverage.

## Watchdogs and failure evidence

Queue and eBPF workers share a watchdog and the same dump/break handling.
The watchdog continues monitoring through worker shutdown and thread rundown.
Its observations are read-only; publication and progress updates belong to the
worker or controlling thread.

The ten-second queue watchdog measures lack of progress between completed
setup, datapath, and fuzzer phases, rather than total iteration duration.

On a stall, `-WatchdogCmd` executes the configured diagnostic command (or breaks
when set to `break`). The wrapper normally captures a live dump; use
`-BreakOnWatchdog` when a debugger is attached to the test machine.
A watchdog live dump is not itself proof of a system bugcheck.

CI converts and uploads traces under its stress-log artifacts, including
`spinxsk_<driver>` traces, eBPF traces, and any watchdog dump. Retain the source
SHA, CI attempt, OS build, driver, architecture, and configuration with the
failure evidence. Runner disconnection alone does not distinguish a guest
bugcheck from a host or network failure.

For manual runs, retrieve logs using the remote workflow before inspecting or
converting them. After a bugcheck, recover the separate test machine and verify
that its drivers are clean before another run. Do not mask missing evidence,
disable fault injection, lower success thresholds, or increase watchdog limits
merely to obtain a green result.
