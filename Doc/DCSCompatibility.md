# DCS compatibility

The current source candidate uses **best-effort native compatibility across DCS
updates**, rather than refusing startup solely because the version or binary
identity changed. Required backend APIs must still be present. This does not
guarantee private-interface compatibility or qualify an untested DCS build.
Older bundles retain their original stricter behaviour; use the matching bundle,
Lua and model candidate, not mixed DLLs or a changed version label.

| Component | Aircraft-facing responsibility |
| --- | --- |
| `AH6L.dll` | Aircraft flight model; requires normal simulator flight testing. |
| `RadioOps.dll` | Radio/intercom operations. |
| `StockADF.dll` | Received-bearing ADF. |
| `TGP.dll` | MFD camera and laser services. |

Keep the supplied DLLs, Lua scripts and models together. A DCS update may require
a new component bundle if an interface actually breaks. Missing services
do not establish that the rest of the aircraft is fully usable; universal graceful
degradation is not claimed.

The aircraft repository consumes verified bundles. Component implementation,
build and compatibility-maintenance instructions belong with their corresponding
source, not in the aircraft integration guide. See the [build instructions](../README.md#build-the-project-from-source-developers)
and [trial workflow](TrialWorkflow.md) for bundle use and source delivery.

Successful compilation and offline checks do not prove startup, flight,
rendering, radio/audio, ADF, laser lifetime, hardware, VR or multiplayer acceptance.
Test the exact deployed candidate and record the user's actual observations
before delivery; see [TrialWorkflow.md](TrialWorkflow.md).
