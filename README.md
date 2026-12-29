# Lyrion Bliss Guidance Provider Kit

This repository is the starting point for independently installable Lyrion
guidance providers. A provider supplies bounded secondary evidence to a host's
existing host-admitted candidate pool; it never admits a track or bypasses a
host's repeat and quality constraints.

Use the kit for configuration-only Perl providers, language-neutral JSONL
providers, or high-volume Rust providers. The native protocol is owned by
[`bliss-playlist-guidance-spi`](https://github.com/chrober/bliss-playlist-guidance-spi).
The canonical host settings UI is owned by
[`lms-bliss-guidance-host`](https://github.com/chrober/lms-bliss-guidance-host).

## Reference implementation

[`lms-guidance-library-signals`](https://github.com/chrober/lms-guidance-library-signals)
is the reference implementation for this kit. It demonstrates the complete
provider shape: descriptor, defaults, status, provider-owned settings page,
host overrides, trusted native SPI configuration, and read-only local data
access.

Another example is
[`lms-guidance-lastfm`](https://github.com/chrober/lms-guidance-lastfm); its
repository documents its available sources and requirements.

This branch prepares the kit for SPI v3. The v3 migration is in progress:
use it with matching v3-capable hosts and native providers, not as a claim that
all released hosts and providers have already migrated.

## Provider anatomy

```mermaid
flowchart TB
    Settings["Provider-owned Lyrion settings page"]
    Plugin["Provider Plugin.pm\nDescriptor, defaults, status, native factory"]
    Config["Provider settings\nShared defaults and credentials"]
    Host["Consuming host plugin\nOpt-in and sparse overrides"]
    Shared["Guidance host library\nCanonical renderer and policy"]
    Perl["Optional Perl-only provider logic"]
    Native["Optional native provider executable"]
    Spi["bliss-guidance-jsonl-v3"]

    Settings --> Config
    Config --> Plugin
    Plugin --> Host
    Host --> Shared
    Plugin --> Perl
    Plugin --> Native
    Shared --> Spi
    Spi --> Native
```

A provider may be Perl-only. A native executable is appropriate when bounded
candidate scoring is high-volume or needs a language-neutral SPI; it is not a
requirement for discovery or settings integration.

## Provider discovery and execution flow

```mermaid
sequenceDiagram
    participant U as User
    participant H as Host plugin
    participant P as Provider plugin
    participant N as Native provider
    participant R as Provider data source

    H->>P: Read descriptor, defaults, and status
    P-->>H: Provider metadata and shared defaults
    U->>H: Enable provider and save host overrides
    H->>P: Request trusted native configuration
    P-->>H: Program, resolved options, trusted resources, artifacts
    H->>N: Describe supported policies and scopes
    N-->>H: Manifest with provider channels and requirements
    H->>H: Negotiate host-owned channel policies
    H->>N: Prepare with selected channels, anchors and resources
    N->>R: Read needed local or prepared data
    R-->>N: Evidence data
    N-->>H: Prepared acknowledgement
    H->>N: Score host-admitted candidates
    N-->>H: Bounded signals, rationale, and diagnostics
    H->>N: Close session
    N-->>H: Closed acknowledgement
```

The effective value order is: per-job override, host override, provider
setting, then factory default. **Use inherited default** changes the form and
its source annotation without saving; the ordinary host Save action persists
the chosen host state.

## Authoring a provider

### Choose the provider shape

- **Configuration-only Perl:** discovery, defaults, and lightweight local work.
- **JSONL executable:** any language implementing the native SPI.
- **Rust provider:** recommended for bounded, high-volume candidate scoring.

All shapes publish `guidance_provider_descriptor_v1`. The descriptor provides
stable identity, capabilities, settings schema, and safe native-backend
metadata. It does not contain raw HTML, JavaScript, CSS, or form callbacks.

### Settings ownership

Every provider has its own Lyrion settings page. It owns credentials, source
behaviour, diagnostics, and shared defaults. A consuming host owns whether the
provider is enabled and its sparse per-host overrides.

Hosts render provider controls from the descriptor. `render_as => 'slider'`
must stay a Material Skin slider; `render_as => 'number'` must stay a simple
number field. Do not build custom host markup for a provider.

### Native execution

Implement the under-development [`bliss-guidance-jsonl-v3` contract](https://github.com/chrober/bliss-playlist-guidance-spi/blob/feature/guidance-spi-v3/SPI_V3.md)
for a v3 executable provider. The Lyrion discovery descriptor remains version
1; its `native_spi` declares version 3 and the v3 protocol. The native factory
receives the resolved settings hash and trusted context separately. Its result
declares `spi_version => 3`; it does not select channels or set their weights.
The host derives its choices from the resolved controls and negotiates them
with the native manifest.

A provider may expose `guidance_provider_process_environment_v1` for private
launch-only values. Return an environment-variable map from trusted provider
settings; do not put credentials in the descriptor, native options, request,
artifacts, or diagnostic output. Lab and Better Call Bliss development paths
isolate declared private values by provider when using a compatible native
host. Better Call Bliss with an older optimizer omits those credentials rather
than passing them to unrelated providers. Process-environment isolation is not
an operating-system sandbox against other suitably privileged processes.

For Lab's v3 development path, `native_spi.host_budget_ms` may declare a
positive end-to-end budget hint in milliseconds, covering acquisition,
preparation and scoring. Lab defaults to 2,000 ms and caps hints at 15,000 ms;
the host retains authority over this limit. This hint is separate from the
native factory's `timeout_ms` and does not guarantee a request will complete.
Other hosts may apply their own limits; this is not a native JSONL field.
For latency-sensitive hosts, `native_spi.realtime_score_deadline_ms` may also
declare a positive native session budget. Lab passes it as the trusted
`realtime_budget_ms` preparation hint and the native request deadline, capped
by its host budget. Other hosts may ignore this real-time hint.

Trusted host code supplies the program, artifacts, resources and options.
Never accept executable paths, database paths or network destinations from
settings form values. Native providers return structured signals and
diagnostics; hosts decide how to render explanations. Structured v3
explanation propagation and fully generic host selection are still under
development, so the scaffold is not a guarantee of interoperability with
current releases.

#### Scoring interpretation (Lab v3 development)

An integer control bound to a `guidance_channel` may declare these optional
host-side scoring hints. The Lab v3 development branch uses them; support in
other hosts and capability negotiation are not yet established.

- `guidance_signal_interpretation`: `signed_score` (default), `positive_score`,
  or `positive_presence` (a positive score becomes 1; other scores become 0).
- `guidance_confidence_handling`: `multiply` (default) or `ignore`. The latter
  deliberately excludes confidence from the host's weighting calculation.
- `guidance_combination`: `bounded_sum` (default), `independent` (multiply
  independently calculated adjustments), or `bounded_family`. A bounded family
  uses the signal observation's `guidance_family_v1` identifier to normalize
  selected weights within that candidate's family; separate families combine
  independently. Signals without a valid family are not scored as family
  members. Family identities are local to the provider.

Declare non-default interpretations only when they reflect the provider's
intended semantics. These hints do not select channels or set their weights;
the host remains responsible for its selection policy. Do not rely on them
with a host that has not explicitly implemented these semantics.

For host loggers that support the optional `listening_history_logging`
presentation, the provider maps standard observation roles to its own channel
IDs and control keys, and maps its family IDs to the standard listening-history
families. The underlying observations carry values such as play count or dates;
the host retains control of formatting. This is presentation metadata, not an
extra scoring pass. Hosts that do not support it can still report the generic
channels and explanations.

#### Trusted preparation context

On the v3 branches the host supplies `job_id`, ordered `anchors` and
`selected_channels` to the native factory. Use the supplied IDs as-is.
The host resolves the policy before acquisition. A provider must not
reselect candidates or send back its own channel selections.

- Lab supplies the frozen DSTM pool in `candidates`, plus `candidate_tracks`
  and `anchor_tracks` for local object access. Never serialize Track objects.
- Better Call Bliss supplies `candidate_identity_artifact` (path and SHA-256)
  instead of materializing the full library. Leave this host-owned file in
  place. Native scoring sees changing shortlists, not the entire inventory.
  The generic acquisition hook receives the same identity and policy values
  as the factory. Its callback budget defaults to 2 seconds and is capped at
  15 seconds via `native_spi.host_budget_ms`. Use asynchronous work: a
  blocking Perl call cannot be interrupted by a Lyrion timer.

#### Immutable resources and leases

For a v3 snapshot or generation-guarded resource, the trusted native factory
returns the complete descriptors in `resources_v3`; do not put consistency
metadata in legacy `resources` or provider options. The native provider must
verify the declared generation and reject mismatches.

A snapshot and its private artifacts must remain available until the native
reader is confirmed reaped or explicitly proven never started. Both hosts offer a trusted
`register_resource_lease_v1` callback for a provider-owned durable lease. See
the [shared host lease contract](https://github.com/chrober/lms-bliss-guidance-host/blob/feature/guidance-spi-v3/README.md#immutable-resource-leases-v3-development)
for the exact registration and release rules. Check that the host offers this
callback before relying on it; unsupported hosts must fail closed.

An acquisition that creates its own artifact may return `artifact_lease_v1`
with a durable guard and a release callback. Its native factory receives that
lease as `provider_artifact_lease_v1` and registers it with the exact artifact
and resource descriptors. Both host development branches support this handoff.
Keep the artifact on disk after process exit until reader completion is
confirmed. Neither the guard nor the callback is sent over the native SPI.

A provider may register a freshness check through the host's trusted
`register_freshness_lease_v1` callback. When its optional resource can safely be
omitted, it may set `retry_without_optional_resource_v1` on that lease. Lab's
development branch can then make one further factory call with
`omit_optional_resource_v1` set in the trusted context. The provider must omit
the optional resource and still produce a valid configuration; it must not
weaken verification of resources it retains. This retry is not guaranteed: it
requires remaining host time and proof that the previous reader was reaped or
never started. An unconfirmed reader retains its lease and is not retried.
Hosts are not required to support this local callback or retry hint; neither is
part of the native JSONL protocol.

This integration is still in development: not all hosts support these leases.
Hosts can reconcile retained leases when verifiable reader-completion evidence
becomes available; a timeout or lost response is not such evidence. Providers
supporting recovery must make cleanup safe to retry, including when a previous
attempt already removed their own artifact. The shared host lease contract
describes the required identity and ownership checks.

For host-localized reporting, a provider may add `presentation` to its Lyrion
descriptor. `channel_labels` maps declared native channel IDs to provider
string tokens; `explanations` maps native v3 `message_key` values to string
tokens. Tokens are uppercase letters, digits and underscores. A translated
explanation can use named `%{parameter}` placeholders for scalar v3
parameters. For example:

```perl
presentation => {
    channel_labels => { personal_rating => 'EXAMPLE_RATING_LABEL' },
    explanations => { 'rating.observed' => 'EXAMPLE_RATING_OBSERVED' },
},
```

Declare the corresponding strings in the provider's `strings.txt`. Return
structured keys and parameters from the native executable, not translated
text or HTML. Hosts can display a safe fallback when a token or provider is
unavailable; they must escape text for HTML. Avoid credentials and other
sensitive data in explanation parameters.

### Testing and packaging

Run `tests/scaffold_contract.t` to check the example descriptor and factory.
To additionally check the scaffold against a host checkout, set
`BLISS_GUIDANCE_HOST_ROOT` to that checkout and run `tests/host_integration.t`.
This verifies discovery and configuration, not native execution or scoring;
the scaffold's executable path is a placeholder.
The scaffold reports itself unavailable until an author replaces that path
and implements a real backend availability check.

Copy the template, replace its example IDs, and retain its separate provider
settings page. Start from
`fixtures/provider-descriptor-v1-all-controls.json`. Add a provider contract
test for descriptor validity, defaults, status, and native configuration. Use
the standard settings footer so users always save explicitly. Package the
provider as an ordinary Lyrion extension; hosts discover enabled provider
modules at runtime and default them to disabled.
